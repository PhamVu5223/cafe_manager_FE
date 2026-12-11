// lib/send_notification_page.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';

/// Quản lý / admin: gửi thông báo cho một hoặc nhiều người.
class SendNotificationPage extends StatefulWidget {
  const SendNotificationPage({super.key});

  @override
  State<SendNotificationPage> createState() => _SendNotificationPageState();
}

class _SendNotificationPageState extends State<SendNotificationPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtl = TextEditingController();
  final _bodyCtl = TextEditingController();

  List<Map<String, dynamic>> _people = [];
  final Set<int> _selected = {};
  String _q = '';
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleCtl.dispose();
    _bodyCtl.dispose();
    super.dispose();
  }

  String _roleName(String? r) {
    switch (r) {
      case 'admin':
        return 'Admin';
      case 'quan_ly':
        return 'Quản lý';
      default:
        return 'Nhân viên';
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Supabase.instance.client.rpc(
        'tb_ds_nguoi_nhan',
        params: {'p_sdt': AppSession.sdt, 'p_password': AppSession.password},
      );
      final list = (res as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() => _people = list);
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _selectWhere(bool Function(Map<String, dynamic>) test) {
    setState(() {
      _selected
        ..clear()
        ..addAll(_people.where(test).map((n) => n['manhansu'] as int));
    });
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hãy chọn ít nhất 1 người nhận')),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gửi thông báo?'),
        content: Text(
            'Thông báo sẽ được gửi đến ${_selected.length} người và không thu hồi được.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Gửi'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _sending = true);
    try {
      final res = await Supabase.instance.client.rpc('tb_gui', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_tieude': _titleCtl.text.trim(),
        'p_noidung': _bodyCtl.text.trim(),
        'p_nguoinhan': _selected.toList(),
      });
      final n = (res as Map)['so_nguoi'];
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã gửi thông báo đến $n người')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errText(e))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Gửi thông báo'),
      ),
      body: _body(),
      bottomNavigationBar: (_loading || _error != null) ? null : _bottomBar(),
    );
  }

  Widget _bottomBar() {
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
              child: Text('Đã chọn ${_selected.length} người',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppStyle.ink)),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppStyle.primary,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppStyle.radius)),
              ),
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
                  : const Icon(Icons.send),
              label: const Text('Gửi thông báo'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!,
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

    final q = _q.trim().toLowerCase();
    final shown = q.isEmpty
        ? _people
        : _people
        .where((n) =>
    '${n['tennhansu']}'.toLowerCase().contains(q) ||
        '${n['sdt']}'.contains(q))
        .toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Nội dung
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppStyle.radius),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Nội dung',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: AppStyle.primary)),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _titleCtl,
                      maxLength: 150,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Tiêu đề',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().length < 2)
                          ? 'Nhập tiêu đề (từ 2 ký tự)'
                          : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _bodyCtl,
                      maxLength: 1000,
                      minLines: 4,
                      maxLines: 8,
                      decoration: const InputDecoration(
                        labelText: 'Nội dung (không bắt buộc)',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Người nhận
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppStyle.radius),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Người nhận',
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: AppStyle.primary)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      ActionChip(
                        label: const Text('Tất cả'),
                        onPressed: () => _selectWhere((_) => true),
                      ),
                      ActionChip(
                        label: const Text('Chỉ nhân viên'),
                        onPressed: () =>
                            _selectWhere((n) => n['vaitro'] == 'nhan_vien'),
                      ),
                      ActionChip(
                        label: const Text('Chỉ quản lý'),
                        onPressed: () =>
                            _selectWhere((n) => n['vaitro'] == 'quan_ly'),
                      ),
                      ActionChip(
                        label: const Text('Bỏ chọn'),
                        onPressed: () => setState(_selected.clear),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (v) => setState(() => _q = v),
                    decoration: InputDecoration(
                      hintText: 'Tìm theo tên hoặc số điện thoại',
                      prefixIcon:
                      const Icon(Icons.search, color: AppStyle.soft),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppStyle.radius),
                        borderSide: const BorderSide(color: AppStyle.line),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (shown.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: Text('Không có người nào',
                            style: TextStyle(color: AppStyle.soft)),
                      ),
                    )
                  else
                    for (final n in shown)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: AppStyle.primary,
                        value: _selected.contains(n['manhansu'] as int),
                        onChanged: (v) => setState(() {
                          final id = n['manhansu'] as int;
                          if (v == true) {
                            _selected.add(id);
                          } else {
                            _selected.remove(id);
                          }
                        }),
                        title: Text('${n['tennhansu']}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppStyle.ink)),
                        subtitle: Text(
                            '${n['sdt']} · ${_roleName(n['vaitro'] as String?)}',
                            style: const TextStyle(
                                fontSize: 12, color: AppStyle.soft)),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
