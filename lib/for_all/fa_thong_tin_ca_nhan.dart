// lib/profile_page.dart
// ĐỔI TÊN FILE NÀY THÀNH: dc_profile_page.dart (thư mục for_all/) - dùng
// Refactor > Rename trong Android Studio để tự sửa mọi import liên quan.
//
// THÔNG TIN CÁ NHÂN (mọi vai trò): xem, sửa họ tên / giới tính, đổi mật khẩu
// và ĐĂNG KÝ / ĐỔI EMAIL. Email dùng để tự đặt lại mật khẩu khi quên (không cần admin):
// nhập email -> hệ thống gửi mã 6 số về email đó -> nhập mã để xác nhận (hàm tk_gui_ma_email,
// tk_xacnhan_email trong 19_email_mat_khau.sql).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fa_app_style.dart';
import 'fa_app_session.dart';
import 'fa_doi_mat_khau.dart';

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

  /// Mở hộp thoại đăng ký / đổi email. Thành công thì cập nhật email vào phiên đăng nhập.
  Future<void> _emailFlow() async {
    final r = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EmailDialog(current: _u['email'] as String?),
    );
    if (r == null || !mounted) return;
    _u.addAll(r);
    setState(() {});
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã xác nhận email')));
  }

  @override
  Widget build(BuildContext context) {
    final name = '${_u['tennhansu'] ?? ''}'.trim();
    final email = '${_u['email'] ?? ''}'.trim();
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
                    _row('Email', email.isEmpty ? 'Chưa đăng ký' : email),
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
                    // Email để tự đặt lại mật khẩu khi quên
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                          email.isEmpty
                              ? Icons.mark_email_unread_outlined
                              : Icons.mark_email_read_outlined,
                          color: email.isEmpty ? AppStyle.danger : AppStyle.primary),
                      title: Text(email.isEmpty ? 'Thêm email' : 'Đổi email',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, color: AppStyle.ink)),
                      subtitle: Text(
                          email.isEmpty
                              ? 'Chưa có email: nếu quên mật khẩu bạn phải nhờ admin. '
                              'Thêm email để tự đặt lại.'
                              : 'Quên mật khẩu sẽ nhận mã xác nhận qua email này.',
                          style: const TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _emailFlow,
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

/// Hộp thoại đăng ký / đổi email gồm 2 bước:
///   1) nhập email -> server gửi mã 6 số về email đó;
///   2) nhập mã -> server lưu email. Trả về thông tin tài khoản mới (có email) khi thành công.
class _EmailDialog extends StatefulWidget {
  final String? current;
  const _EmailDialog({required this.current});

  @override
  State<_EmailDialog> createState() => _EmailDialogState();
}

class _EmailDialogState extends State<_EmailDialog> {
  final _emailCtl = TextEditingController();
  final _codeCtl = TextEditingController();
  bool _codeStep = false; // false = đang nhập email, true = đang nhập mã
  bool _loading = false;
  String? _error;
  String _emailChe = '';
  int _cooldown = 0; // đếm ngược cho nút "Gửi lại mã"
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _emailCtl.dispose();
    _codeCtl.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  String _clean(Object e) =>
      e is PostgrestException ? e.message : 'Lỗi kết nối: $e';

  /// Gửi mã về email vừa nhập.
  Future<void> _sendCode() async {
    final email = _emailCtl.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Email không hợp lệ');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = Map<String, dynamic>.from(await Supabase.instance.client
          .rpc('tk_gui_ma_email', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_email': email,
      }) as Map);
      if (!mounted) return;
      _emailChe = '${r['email_che']}';
      setState(() => _codeStep = true);
      _startCooldown();
    } catch (e) {
      if (mounted) setState(() => _error = _clean(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Nhập mã để xác nhận và lưu email.
  Future<void> _verify() async {
    final code = _codeCtl.text.trim();
    if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
      setState(() => _error = 'Mã gồm 6 chữ số');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = Map<String, dynamic>.from(await Supabase.instance.client
          .rpc('tk_xacnhan_email', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_ma': code,
      }) as Map);
      if (!mounted) return;
      if (r['ok'] == true) {
        Navigator.pop(context, Map<String, dynamic>.from(r['user'] as Map));
      } else {
        setState(() => _error = '${r['ly_do']}');
      }
    } catch (e) {
      if (mounted) setState(() => _error = _clean(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_codeStep
          ? 'Nhập mã xác nhận'
          : (widget.current == null ? 'Thêm email' : 'Đổi email')),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!_codeStep) ...[
                const Text(
                  'Hệ thống sẽ gửi mã 6 số về email này để xác nhận bạn là chủ email. '
                      'Mỗi email chỉ dùng cho một tài khoản.',
                  style: TextStyle(fontSize: 13, color: AppStyle.soft),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _emailCtl,
                  autofocus: true,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.email_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
              ] else ...[
                Text(
                  'Mã 6 số đã gửi đến $_emailChe (hiệu lực 10 phút). '
                      'Nếu không thấy, hãy kiểm tra thư mục Spam.',
                  style: const TextStyle(fontSize: 13, color: AppStyle.soft),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _codeCtl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Mã xác nhận',
                    prefixIcon: Icon(Icons.pin_outlined),
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: (_loading || _cooldown > 0) ? null : _sendCode,
                    child: Text(_cooldown > 0
                        ? 'Gửi lại mã sau ${_cooldown}s'
                        : 'Gửi lại mã'),
                  ),
                ),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_error!,
                      style: const TextStyle(color: AppStyle.danger)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
          onPressed: _loading ? null : (_codeStep ? _verify : _sendCode),
          child: _loading
              ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: Colors.white),
          )
              : Text(_codeStep ? 'Xác nhận' : 'Gửi mã'),
        ),
      ],
    );
  }
}