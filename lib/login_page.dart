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

  /// Số lần nhập sai liên tiếp với cùng một số điện thoại.
  /// Sai đủ [_maxFails] lần mới hiện hộp thoại gợi ý cấp lại mật khẩu.
  static const _maxFails = 4;
  int _fails = 0;
  String _failPhone = '';

  @override
  void initState() {
    super.initState();
    // Tự điền số điện thoại đăng nhập gần nhất (nếu có), cho tiện lần sau.
    AppSession.docSdtGanNhat().then((sdt) {
      if (mounted && sdt.isNotEmpty) setState(() => _sdtCtl.text = sdt);
    });
  }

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
      // Lấy mã thiết bị (tự sinh, lưu bền trên máy) để server có thể
      // nhận ra "thiết bị lạ" và báo cho quản lý khi cần.
      final thietBiId = await AppSession.layThietBiId();
      final res = await Supabase.instance.client.rpc(
        'login_staff',
        params: {
          'p_sdt': _sdtCtl.text.trim(),
          'p_password': _pwCtl.text,
          'p_thietbi_id': thietBiId,
          'p_ten_thietbi': AppSession.tenLoaiThietBi(),
        },
      );
      if (!mounted) return;

      if (res == null) {
        final phone = _sdtCtl.text.trim();
        // Đổi sang số điện thoại khác thì đếm lại từ đầu
        if (phone != _failPhone) {
          _failPhone = phone;
          _fails = 0;
        }
        _fails++;
        if (_fails >= _maxFails) {
          // Sai đủ 4 lần: hỏi người dùng có quên mật khẩu không
          _fails = 0;
          setState(() => _error = 'Sai số điện thoại hoặc mật khẩu');
          showWrongPasswordDialog(context, phone: phone);
        } else {
          setState(() => _error =
          'Sai số điện thoại hoặc mật khẩu (lần $_fails/$_maxFails)');
        }
        return;
      }

      final user = Map<String, dynamic>.from(res as Map);
      final role = '${user['vaitro']}'.trim().toLowerCase();
      // Tài khoản đã bị vô hiệu hóa (xóa mềm): chỉ vào được màn hình xem phiếu lương
      final disabled = user['trangthai'] == 'vo_hieu';
      final next = disabled ? DisabledMenu(user: user) : _menuFor(role, user);

      if (next == null) {
        setState(() => _error =
        'Tài khoản chưa có vai trò hợp lệ (vaitro: ${user['vaitro']})');
        return;
      }

      _fails = 0;
      AppSession.sdt = _sdtCtl.text.trim();
      // Từ đây về sau, phiên làm việc lưu MÃ PHIÊN (token) do server cấp
      // thay vì lưu mật khẩu thật trong RAM - các RPC khác dùng mã này
      // thay cho mật khẩu, server tự nhận ra và xác thực bằng token.
      // Nếu vì lý do nào đó server chưa trả token (vd: chưa cập nhật DB),
      // vẫn tạm dùng mật khẩu thật để không làm gãy luồng đăng nhập.
      final token = user['phien_token'];
      AppSession.password =
      (token is String && token.isNotEmpty) ? token : _pwCtl.text;
      AppSession.luuSdtGanNhat(AppSession.sdt); // ghi nhớ SĐT cho lần sau
      AppSession.batDauTheoDoiPhien(); // bắt đầu đếm 5 phút không thao tác

      // Mật khẩu tạm do admin cấp: bắt buộc đổi trước khi vào app
      final mustChange = user['phaidoimk'] == true && !disabled;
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