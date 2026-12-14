// lib/change_password_page.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';
import 'login_page.dart';
import 'leave_shift_widgets.dart'; // confirmDialog() - hỏi xác nhận trước khi đăng xuất

/// Tự đổi mật khẩu (mọi vai trò).
/// forced = true: dùng khi admin cấp mật khẩu tạm / tài khoản mới, bắt buộc đổi
/// trước khi vào app. Đổi xong sẽ chuyển sang trang [next].
class ChangePasswordPage extends StatefulWidget {
  final bool forced;
  final Widget? next;
  const ChangePasswordPage({super.key, this.forced = false, this.next});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _curCtl = TextEditingController();
  final _newCtl = TextEditingController();
  final _confirmCtl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  /// Đang bắt buộc đổi (mật khẩu tạm/mặc định): lấy luôn mật khẩu vừa đăng nhập,
  /// không bắt nhập lại. Đổi tự nguyện thì dùng ô "Mật khẩu hiện tại".
  String get _current => widget.forced ? AppSession.password : _curCtl.text;

  @override
  void dispose() {
    _curCtl.dispose();
    _newCtl.dispose();
    _confirmCtl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.rpc('tk_doi_matkhau', params: {
        'p_sdt': AppSession.sdt,
        'p_password': _current,
        'p_matkhau_moi': _newCtl.text,
      });
      // Lưu ý: phiên đang dùng mã phiên (token) do server cấp khi đăng
      // nhập, KHÔNG phải mật khẩu thật, nên không cần (và không được)
      // gán mật khẩu mới vào đây - token vẫn còn hiệu lực bình thường
      // dù mật khẩu đã đổi, không bị ảnh hưởng.
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Đã đổi mật khẩu')));
      if (widget.forced && widget.next != null) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => widget.next!),
        );
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      final m = errText(e);
      if (mounted) {
        setState(() => _error =
        m.contains('Sai thong tin') ? 'Mật khẩu hiện tại không đúng' : m);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _field(String label, {bool toggle = false}) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppStyle.radius),
      borderSide: const BorderSide(color: AppStyle.line),
    );
    return InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline, color: AppStyle.primary),
      suffixIcon: toggle
          ? IconButton(
        icon: Icon(_obscure
            ? Icons.visibility_outlined
            : Icons.visibility_off_outlined),
        onPressed: () => setState(() => _obscure = !_obscure),
      )
          : null,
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
    return PopScope(
      canPop: !widget.forced, // đang bắt buộc đổi thì không cho quay lại
      child: Scaffold(
        backgroundColor: AppStyle.background,
        appBar: AppBar(
          backgroundColor: AppStyle.primary,
          foregroundColor: Colors.white,
          automaticallyImplyLeading: !widget.forced,
          title: const Text('Đổi mật khẩu'),
          actions: [
            if (widget.forced)
              IconButton(
                tooltip: 'Đăng xuất',
                icon: const Icon(Icons.logout),
                onPressed: () async {
                  final sure = await confirmDialog(context,
                      title: 'Đăng xuất?',
                      message:
                      'Bạn chưa đổi mật khẩu. Lần sau đăng nhập vẫn sẽ phải đổi trước khi vào app.',
                      okText: 'Đăng xuất',
                      danger: true);
                  if (sure != true) return;
                  await AppSession.dangXuat();
                  if (!context.mounted) return;
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(builder: (_) => const LoginPage()),
                        (_) => false,
                  );
                },
              ),
          ],
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.forced)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3E0),
                        borderRadius: BorderRadius.circular(AppStyle.radius),
                        border: Border.all(color: const Color(0xFFFFB74D)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline,
                              size: 20, color: Color(0xFFE65100)),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Bạn đang dùng mật khẩu mặc định do admin cấp. '
                                  'Chỉ cần nhập mật khẩu mới và xác nhận lại để tiếp tục.',
                              style: TextStyle(
                                  fontSize: 13, color: AppStyle.ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!widget.forced) ...[
                            TextFormField(
                              controller: _curCtl,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.next,
                              decoration:
                              _field('Mật khẩu hiện tại', toggle: true),
                              validator: (v) => (v == null || v.isEmpty)
                                  ? 'Nhập mật khẩu hiện tại'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                          ],
                          TextFormField(
                            controller: _newCtl,
                            obscureText: _obscure,
                            textInputAction: TextInputAction.next,
                            decoration: _field('Mật khẩu mới (từ 6 ký tự)',
                                toggle: widget.forced),
                            validator: (v) {
                              if (v == null || v.length < 6) {
                                return 'Mật khẩu mới phải từ 6 ký tự';
                              }
                              if (v.length > 72) return 'Tối đa 72 ký tự';
                              if (v == _current) {
                                return 'Mật khẩu mới phải khác mật khẩu cũ';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _confirmCtl,
                            obscureText: _obscure,
                            onFieldSubmitted: (_) => _submit(),
                            decoration: _field('Nhập lại mật khẩu mới'),
                            validator: (v) => v != _newCtl.text
                                ? 'Mật khẩu nhập lại không khớp'
                                : null,
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Text(_error!,
                                style:
                                const TextStyle(color: AppStyle.danger)),
                          ],
                          const SizedBox(height: 20),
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
                              onPressed: _loading ? null : _submit,
                              child: _loading
                                  ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white),
                              )
                                  : const Text('Đổi mật khẩu',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600)),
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