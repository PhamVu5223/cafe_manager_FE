// lib/profile_page.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';
import 'change_password_page.dart';

/// Thông tin cá nhân (mọi vai trò): xem, sửa họ tên / giới tính, đổi mật khẩu.
/// Sửa xong thì cập nhật luôn vào map [user] của phiên đăng nhập.
class ProfilePage extends StatefulWidget {
  final Map<String, dynamic> user;
  const ProfilePage({super.key, required this.user});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic> get _u => widget.user;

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

  String _date(dynamic v) => v == null ? '-' : ngayVN('$v');

  Widget _row(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(k, style: const TextStyle(color: AppStyle.soft)),
        ),
        Expanded(
          child: Text(v,
              style: const TextStyle(
                  color: AppStyle.ink, fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );

  Future<void> _edit() async {
    final r = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _EditDialog(
        name: '${_u['tennhansu'] ?? ''}'.trim(),
        gender: _u['gioitinh'] as String?,
      ),
    );
    if (r == null) return;

    try {
      final res = await Supabase.instance.client.rpc('tk_sua_thongtin', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_ten': r['ten'],
        'p_gioitinh': r['gioitinh'],
      });
      _u.addAll(Map<String, dynamic>.from(res as Map));
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Đã cập nhật thông tin')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errText(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = '${_u['tennhansu'] ?? ''}'.trim();
    final role = _u['vaitro'] as String?;
    final isAdmin = role == 'admin';
    final rate = (_u['luongtheogio'] as num?) ?? 0;
    final allowance = (_u['phucap'] as num?) ?? 0;

    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Thông tin cá nhân'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Thẻ đầu
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppStyle.primary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: Colors.white,
                      child: Text(
                        name.isEmpty ? '?' : name[0].toUpperCase(),
                        style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: AppStyle.primary),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name.isEmpty ? 'Chưa có tên' : name,
                              style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white)),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white24,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(_roleName(role),
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Thông tin
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppStyle.radius),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Thông tin',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: AppStyle.primary)),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                              foregroundColor: AppStyle.primary),
                          onPressed: _edit,
                          icon: const Icon(Icons.edit, size: 18),
                          label: const Text('Sửa thông tin'),
                        ),
                      ],
                    ),
                    _row('Mã nhân sự', '${_u['manhansu'] ?? '-'}'),
                    _row('Họ tên', name.isEmpty ? '-' : name),
                    _row('Giới tính', '${_u['gioitinh'] ?? '-'}'),
                    _row('Số điện thoại', '${_u['sdt'] ?? '-'}'),
                    _row('Ngày vào làm', _date(_u['ngayvaolam'])),
                    if (_u['ngaybonhiem'] != null)
                      _row('Ngày bổ nhiệm', _date(_u['ngaybonhiem'])),
                    if (!isAdmin) ...[
                      _row('Lương theo giờ', '${vnd(rate)} đ'),
                      _row('Phụ cấp', '${vnd(allowance)} đ'),
                    ],
                    const SizedBox(height: 4),
                    const Text(
                      'Số điện thoại, lương và phụ cấp do quản lý / admin cập nhật.',
                      style: TextStyle(fontSize: 11, color: AppStyle.soft),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Bảo mật
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppStyle.radius),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Bảo mật',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: AppStyle.primary)),
                    const SizedBox(height: 6),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.lock_reset,
                          color: AppStyle.primary),
                      title: const Text('Đổi mật khẩu',
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppStyle.ink)),
                      subtitle: const Text(
                          'Chỉ bạn mới đổi được mật khẩu của mình.',
                          style: TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const ChangePasswordPage()),
                      ),
                    ),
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

/// Hộp thoại sửa họ tên và giới tính. Trả về {'ten': ..., 'gioitinh': ...}.
class _EditDialog extends StatefulWidget {
  final String name;
  final String? gender;
  const _EditDialog({required this.name, required this.gender});

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtl;
  String? _gender;

  @override
  void initState() {
    super.initState();
    _nameCtl = TextEditingController(text: widget.name);
    _gender = (widget.gender == 'Nam' || widget.gender == 'Nữ')
        ? widget.gender
        : null;
  }

  @override
  void dispose() {
    _nameCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Sửa thông tin cá nhân'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameCtl,
                autofocus: true,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Họ tên'),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Họ tên phải từ 2 ký tự'
                    : null,
              ),
              DropdownButtonFormField<String>(
                value: _gender,
                decoration: const InputDecoration(labelText: 'Giới tính'),
                items: const [
                  DropdownMenuItem(value: 'Nam', child: Text('Nam')),
                  DropdownMenuItem(value: 'Nữ', child: Text('Nữ')),
                ],
                onChanged: (v) => setState(() => _gender = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'ten': _nameCtl.text.trim(),
              'gioitinh': _gender ?? '',
            });
          },
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}