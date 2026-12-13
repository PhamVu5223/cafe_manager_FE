// lib/forgot_password_page.dart
//
// QUÊN MẬT KHẨU
// Có 2 cách tùy tài khoản đã đăng ký email hay chưa (server tự quyết định):
//   - ĐÃ có email : gửi mã 6 số về email -> nhập mã + mật khẩu mới -> đổi ngay, KHÔNG cần admin.
//   - CHƯA có email: gửi yêu cầu cho admin cấp lại mật khẩu 123456 (như trước).
// Các hàm công khai (login_page.dart đang dùng):
//   showWrongPasswordDialog : hộp thoại "đăng nhập sai, bạn quên mật khẩu?"
//   showForgotPasswordDialog: hộp thoại quên mật khẩu nhiều bước
// Hàm server: quenmk_bat_dau, quenmk_xacnhan (xem 19_email_mat_khau.sql).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';

/// Hộp thoại 1: hiện khi đăng nhập sai. Hỏi người dùng có quên mật khẩu không.
Future<void> showWrongPasswordDialog(BuildContext context,
    {String phone = ''}) async {
  final forgot = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.error_outline, color: AppStyle.danger, size: 36),
      title: const Text('Đăng nhập không thành công'),
      content: const Text(
        'Sai số điện thoại hoặc mật khẩu.\nBạn đã quên mật khẩu?',
        textAlign: TextAlign.center,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Thử lại'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Quên mật khẩu'),
        ),
      ],
    ),
  );
  if (forgot == true && context.mounted) {
    await showForgotPasswordDialog(context, initialPhone: phone);
  }
}

/// Hộp thoại 2: quên mật khẩu (nhập số điện thoại -> mã email hoặc yêu cầu admin).
Future<void> showForgotPasswordDialog(BuildContext context,
    {String initialPhone = ''}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ForgotDialog(initialPhone: initialPhone),
  );
}

/// Các bước của hộp thoại.
enum _Step {
  phone, // nhập số điện thoại
  code, // nhập mã email + mật khẩu mới
  adminSent, // đã gửi yêu cầu cho admin (tài khoản chưa có email)
  done, // đổi mật khẩu thành công
}

class _ForgotDialog extends StatefulWidget {
  final String initialPhone;
  const _ForgotDialog({required this.initialPhone});

  @override
  State<_ForgotDialog> createState() => _ForgotDialogState();
}

class _ForgotDialogState extends State<_ForgotDialog> {
  final _phoneForm = GlobalKey<FormState>();
  final _codeForm = GlobalKey<FormState>();
  late final TextEditingController _sdtCtl;
  final _noteCtl = TextEditingController();
  final _codeCtl = TextEditingController();
  final _pwCtl = TextEditingController();
  final _pw2Ctl = TextEditingController();

  _Step _step = _Step.phone;
  bool _loading = false;
  bool _showPw = false;
  String? _error;
  String _emailChe = ''; // email đã che (la***@gmail.com) để hiện cho người dùng

  // Chờ 60 giây mới được gửi lại mã (khớp với giới hạn trên server)
  int _cooldown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sdtCtl = TextEditingController(text: widget.initialPhone);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sdtCtl.dispose();
    _noteCtl.dispose();
    _codeCtl.dispose();
    _pwCtl.dispose();
    _pw2Ctl.dispose();
    super.dispose();
  }

  /// Đếm ngược 60 giây cho nút "Gửi lại mã".
  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  /// Bước 1 (và "Gửi lại mã"): hỏi server. Tài khoản có email thì server gửi mã,
  /// chưa có email thì server tạo yêu cầu cho admin.
  Future<void> _start() async {
    // Khi bấm "Gửi lại mã" ở bước 2 thì form số điện thoại không còn trên màn hình nên bỏ qua kiểm tra
    if (_step == _Step.phone && !_phoneForm.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = Map<String, dynamic>.from(await Supabase.instance.client
          .rpc('quenmk_bat_dau', params: {
        'p_sdt': _sdtCtl.text.trim(),
        'p_ghichu': _noteCtl.text.trim(),
      }) as Map);
      if (!mounted) return;
      if (r['kieu'] == 'email') {
        _emailChe = '${r['email_che']}';
        setState(() => _step = _Step.code);
        _startCooldown();
      } else {
        setState(() => _step = _Step.adminSent);
      }
    } catch (e) {
      if (mounted) setState(() => _error = _clean(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Bước 2: gửi mã + mật khẩu mới. Đúng mã thì đổi mật khẩu luôn.
  Future<void> _confirm() async {
    if (!_codeForm.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = Map<String, dynamic>.from(await Supabase.instance.client
          .rpc('quenmk_xacnhan', params: {
        'p_sdt': _sdtCtl.text.trim(),
        'p_ma': _codeCtl.text.trim(),
        'p_matkhau_moi': _pwCtl.text,
      }) as Map);
      if (!mounted) return;
      if (r['ok'] == true) {
        setState(() => _step = _Step.done);
      } else {
        setState(() => _error = '${r['ly_do']}');
      }
    } catch (e) {
      if (mounted) setState(() => _error = _clean(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Rút gọn thông báo lỗi của server cho dễ đọc.
  String _clean(Object e) {
    if (e is PostgrestException) return e.message;
    return 'Lỗi kết nối: $e';
  }

  @override
  Widget build(BuildContext context) {
    switch (_step) {
      case _Step.done:
        return _info(Icons.check_circle_outline, 'Đã đổi mật khẩu',
            'Bạn có thể đăng nhập bằng mật khẩu mới.');
      case _Step.adminSent:
        return _info(
          Icons.mark_email_read_outlined,
          'Đã gửi yêu cầu',
          'Nếu số điện thoại thuộc một tài khoản nhân viên hoặc quản lý chưa đăng ký email, '
              'yêu cầu đã được chuyển đến admin.\n\n'
              'Hãy liên hệ admin để được cấp lại mật khẩu 123456, đăng nhập rồi đặt mật khẩu mới. '
              'Bạn nên thêm email trong Thông tin cá nhân để lần sau tự đặt lại được.',
        );
      case _Step.code:
        return _codeDialog();
      case _Step.phone:
        return _phoneDialog();
    }
  }

  /// Hộp thoại thông báo kết quả (thành công / đã gửi admin).
  Widget _info(IconData icon, String title, String text) => AlertDialog(
    icon: Icon(icon, color: AppStyle.primary, size: 40),
    title: Text(title),
    content: Text(text, textAlign: TextAlign.center),
    actions: [
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
        onPressed: () => Navigator.pop(context),
        child: const Text('Đóng'),
      ),
    ],
  );

  /// Bước 1: nhập số điện thoại.
  Widget _phoneDialog() {
    return AlertDialog(
      title: const Text('Quên mật khẩu'),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Form(
            key: _phoneForm,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Nhập số điện thoại của tài khoản. Nếu tài khoản đã đăng ký email, '
                      'mã xác nhận sẽ được gửi về email đó. Nếu chưa, yêu cầu sẽ gửi cho admin.',
                  style: TextStyle(fontSize: 13, color: AppStyle.soft),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _sdtCtl,
                  autofocus: true,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Số điện thoại của tài khoản',
                    prefixIcon: Icon(Icons.phone_outlined),
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                  RegExp(r'^[0-9]{10,11}$').hasMatch((v ?? '').trim())
                      ? null
                      : 'Số điện thoại gồm 10 hoặc 11 chữ số',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _noteCtl,
                  maxLength: 200,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú cho admin (chỉ dùng nếu chưa có email)',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_error != null)
                  Text(_error!, style: const TextStyle(color: AppStyle.danger)),
              ],
            ),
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
          onPressed: _loading ? null : _start,
          child: _loading ? _spinner() : const Text('Tiếp tục'),
        ),
      ],
    );
  }

  /// Bước 2: nhập mã 6 số + mật khẩu mới (+ xác nhận).
  Widget _codeDialog() {
    return AlertDialog(
      title: const Text('Nhập mã xác nhận'),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Form(
            key: _codeForm,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mã 6 số đã được gửi đến $_emailChe (có hiệu lực 10 phút). '
                      'Nếu không thấy, hãy kiểm tra cả thư mục Spam.',
                  style: const TextStyle(fontSize: 13, color: AppStyle.soft),
                ),
                const SizedBox(height: 14),
                TextFormField(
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
                  validator: (v) => RegExp(r'^[0-9]{6}$').hasMatch((v ?? '').trim())
                      ? null
                      : 'Mã gồm 6 chữ số',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _pwCtl,
                  obscureText: !_showPw,
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu mới (6–72 ký tự)',
                    prefixIcon: const Icon(Icons.lock_outline),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                          _showPw ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _showPw = !_showPw),
                    ),
                  ),
                  validator: (v) => (v == null || v.length < 6 || v.length > 72)
                      ? 'Mật khẩu từ 6 đến 72 ký tự'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _pw2Ctl,
                  obscureText: !_showPw,
                  decoration: const InputDecoration(
                    labelText: 'Nhập lại mật khẩu mới',
                    prefixIcon: Icon(Icons.lock_outline),
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                  v == _pwCtl.text ? null : 'Mật khẩu nhập lại chưa khớp',
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!,
                        style: const TextStyle(color: AppStyle.danger)),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: (_loading || _cooldown > 0) ? null : _start,
                    child: Text(_cooldown > 0
                        ? 'Gửi lại mã sau ${_cooldown}s'
                        : 'Gửi lại mã'),
                  ),
                ),
              ],
            ),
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
          onPressed: _loading ? null : _confirm,
          child: _loading ? _spinner() : const Text('Đổi mật khẩu'),
        ),
      ],
    );
  }

  Widget _spinner() => const SizedBox(
    width: 18,
    height: 18,
    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
  );
}