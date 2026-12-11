// lib/forgot_password_page.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';

/// Hộp thoại 1: hiện khi đăng nhập sai. Hỏi người dùng có quên mật khẩu không.
/// Bấm "Quên mật khẩu" thì mở hộp thoại 2 (gửi yêu cầu cho admin).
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

/// Hộp thoại 2: yêu cầu cấp lại mật khẩu gửi đến admin.
/// Người dùng nhập số điện thoại của tài khoản cần cấp lại.
Future<void> showForgotPasswordDialog(BuildContext context,
    {String initialPhone = ''}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ForgotDialog(initialPhone: initialPhone),
  );
}

class _ForgotDialog extends StatefulWidget {
  final String initialPhone;
  const _ForgotDialog({required this.initialPhone});

  @override
  State<_ForgotDialog> createState() => _ForgotDialogState();
}

class _ForgotDialogState extends State<_ForgotDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _sdtCtl;
  final _noteCtl = TextEditingController();
  bool _loading = false;
  bool _sent = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sdtCtl = TextEditingController(text: widget.initialPhone);
  }

  @override
  void dispose() {
    _sdtCtl.dispose();
    _noteCtl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.rpc('gui_yeucau_quen_matkhau', params: {
        'p_sdt': _sdtCtl.text.trim(),
        'p_ghichu': _noteCtl.text.trim(),
      });
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) setState(() => _error = 'Lỗi kết nối: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return AlertDialog(
        icon: const Icon(Icons.mark_email_read_outlined,
            color: AppStyle.primary, size: 40),
        title: const Text('Đã gửi yêu cầu'),
        content: const Text(
          'Nếu số điện thoại thuộc một tài khoản nhân viên hoặc quản lý, '
              'yêu cầu đã được chuyển đến admin.\n\n'
              'Hãy liên hệ admin để nhận mật khẩu tạm, đăng nhập rồi đặt mật khẩu '
              'mới của riêng bạn.',
          textAlign: TextAlign.center,
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
      );
    }

    return AlertDialog(
      title: const Text('Yêu cầu cấp lại mật khẩu'),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Yêu cầu sẽ được gửi đến admin. Hãy nhập số điện thoại của '
                      'tài khoản cần cấp lại mật khẩu.',
                  style: TextStyle(fontSize: 13, color: AppStyle.soft),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _sdtCtl,
                  autofocus: true,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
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
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú cho admin (không bắt buộc)',
                    hintText: 'Ví dụ: họ tên, ca làm thường ngày',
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
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: Colors.white),
          )
              : const Text('Gửi yêu cầu'),
        ),
      ],
    );
  }
}
