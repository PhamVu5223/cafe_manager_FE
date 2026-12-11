// lib/login_page.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';
import 'change_password_page.dart';
import 'forgot_password_page.dart';
import 'menu_pages.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _sdtCtl = TextEditingController();
  final _pwCtl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _sdtCtl.dispose();
    _pwCtl.dispose();
    super.dispose();
  }

  /// Chọn trang menu theo vai trò (cột vaitro): admin, quan_ly, nhan_vien.
  Widget? _menuFor(String role, Map<String, dynamic> user) {
    switch (role) {
      case 'admin':
        return AdminMenu(user: user);
      case 'quan_ly':
        return ManagerMenu(user: user);
      case 'nhan_vien':
        return StaffMenu(user: user);
      default:
        return null;
    }
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await Supabase.instance.client.rpc(
        'login_staff',
        params: {'p_sdt': _sdtCtl.text.trim(), 'p_password': _pwCtl.text},
      );
      if (!mounted) return;

      if (res == null) {
        setState(() => _error = 'Sai số điện thoại hoặc mật khẩu');
        // Đăng nhập sai: hỏi người dùng có quên mật khẩu không
        showWrongPasswordDialog(context, phone: _sdtCtl.text.trim());
        return;
      }

      final user = Map<String, dynamic>.from(res as Map);
      final role = '${user['vaitro']}'.trim().toLowerCase();
      final next = _menuFor(role, user);

      if (next == null) {
        setState(() => _error =
        'Tài khoản chưa có vai trò hợp lệ (vaitro: ${user['vaitro']})');
        return;
      }

      AppSession.sdt = _sdtCtl.text.trim();
      AppSession.password = _pwCtl.text;

      // Mật khẩu tạm do admin cấp: bắt buộc đổi trước khi vào app
      final mustChange = user['phaidoimk'] == true;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
          mustChange ? ChangePasswordPage(forced: true, next: next) : next,
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'Lỗi kết nối: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _field(String label, IconData icon, {Widget? suffix}) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppStyle.radius),
      borderSide: const BorderSide(color: AppStyle.line),
    );
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: AppStyle.primary),
      suffixIcon: suffix,
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppStyle.radius),
        borderSide: const BorderSide(color: AppStyle.primary, width: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: const BoxDecoration(
                      color: AppStyle.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.local_cafe,
                        size: 52, color: Colors.white),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Cafe Manager',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: AppStyle.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Đăng nhập để quản lý nhân sự',
                    style: TextStyle(fontSize: 14, color: AppStyle.soft),
                  ),
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1F6F4E37),
                          blurRadius: 16,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _sdtCtl,
                            textInputAction: TextInputAction.next,
                            keyboardType: TextInputType.phone,
                            decoration:
                            _field('Số điện thoại', Icons.phone_outlined),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Nhập số điện thoại'
                                : null,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _pwCtl,
                            obscureText: _obscure,
                            onFieldSubmitted: (_) => _login(),
                            decoration: _field(
                              'Mật khẩu',
                              Icons.lock_outline,
                              suffix: IconButton(
                                icon: Icon(_obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined),
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                              ),
                            ),
                            validator: (v) => (v == null || v.isEmpty)
                                ? 'Nhập mật khẩu'
                                : null,
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => showForgotPasswordDialog(
                                context,
                                initialPhone: _sdtCtl.text.trim(),
                              ),
                              child: const Text('Quên mật khẩu?'),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 4),
                            Text(_error!,
                                style:
                                const TextStyle(color: AppStyle.danger)),
                          ],
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 52,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppStyle.primary,
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                  BorderRadius.circular(AppStyle.radius),
                                ),
                              ),
                              onPressed: _loading ? null : _login,
                              child: _loading
                                  ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                                  : const Text(
                                'Đăng nhập',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}