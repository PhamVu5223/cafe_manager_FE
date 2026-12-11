// lib/admin_accounts_page.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';

/// Admin: quản lý tài khoản (thêm, đổi vai trò, vô hiệu hóa / kích hoạt lại).
/// Admin không tự ý đặt lại mật khẩu; chỉ cấp khi có yêu cầu (trang Yêu cầu mật khẩu).
class AdminAccountsPage extends StatefulWidget {
  const AdminAccountsPage({super.key});

  @override
  State<AdminAccountsPage> createState() => _AdminAccountsPageState();
}

class _AdminAccountsPageState extends State<AdminAccountsPage> {
  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _error;

  static const _roles = ['admin', 'quan_ly', 'nhan_vien'];
  static const _defaultPw = '123456';

  @override
  void initState() {
    super.initState();
    _load();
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
        'ql_ds_nhansu',
        params: {'p_sdt': AppSession.sdt, 'p_password': AppSession.password},
      );
      final list = (res as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() => _all = list);
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Gọi một hàm admin, báo kết quả rồi tải lại danh sách.
  Future<bool> _call(String fn, Map<String, dynamic> params, String ok) async {
    try {
      await Supabase.instance.client.rpc(fn, params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        ...params,
      });
      if (!mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok)));
      await _load();
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errText(e))));
      }
      return false;
    }
  }

  Future<void> _changeRole(Map<String, dynamic> n) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Đổi vai trò: ${n['tennhansu']}'),
        children: [
          for (final r in _roles)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, r),
              child: Row(
                children: [
                  Icon(
                    n['vaitro'] == r
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: AppStyle.primary,
                  ),
                  const SizedBox(width: 10),
                  Text(_roleName(r)),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked == null || picked == n['vaitro']) return;
    await _call(
      'ad_doi_vaitro',
      {'p_manhansu': n['manhansu'], 'p_vaitro': picked},
      'Đã đổi vai trò thành ${_roleName(picked)}',
    );
  }

  Future<void> _addAccount() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thêm tài khoản'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Tên nhân sự'),
                  validator: (v) => (v ?? '').trim().length < 2
                      ? 'Nhập tên nhân sự'
                      : null,
                ),
                TextFormField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'Số điện thoại (10 hoặc 11 số)'),
                  validator: (v) =>
                  RegExp(r'^[0-9]{10,11}$').hasMatch((v ?? '').trim())
                      ? null
                      : 'Số điện thoại gồm 10 hoặc 11 chữ số',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Tài khoản mới là Nhân viên, mật khẩu mặc định $_defaultPw. '
                      'Người đó phải đổi mật khẩu khi đăng nhập lần đầu.',
                  style: TextStyle(fontSize: 12, color: AppStyle.soft),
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
            child: const Text('Thêm'),
          ),
        ],
      ),
    );

    if (ok == true) {
      await _call(
        'ad_them_nhansu',
        {
          'p_ten': name.text.trim(),
          'p_sdt_moi': phone.text.trim(),
        },
        'Đã thêm tài khoản (mật khẩu mặc định $_defaultPw)',
      );
    }
    name.dispose();
    phone.dispose();
  }

  /// "Xóa" tài khoản = VÔ HIỆU HÓA (xóa mềm): không xóa dữ liệu nào.
  /// Người bị vô hiệu vẫn đăng nhập được nhưng chỉ xem được phiếu lương;
  /// các ca sắp tới bị hủy, không còn đăng ký lịch được. Có thể kích hoạt lại.
  Future<void> _disable(Map<String, dynamic> n) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Vô hiệu hóa tài khoản?'),
        content: Text(
          'Vô hiệu hóa tài khoản ${n['tennhansu']} (${n['sdt']})?\n\n'
              '• Chỉ còn xem được phiếu lương, không dùng được chức năng khác.\n'
              '• Các ca từ hôm nay trở đi (chưa chấm công) bị hủy, không đăng ký lịch tuần sau được nữa.\n'
              '• Dữ liệu chấm công, lương được giữ nguyên.\n'
              '• Có thể kích hoạt lại bất cứ lúc nào.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Vô hiệu hóa'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await _call(
      'ad_vohieu_nhansu',
      {'p_manhansu': n['manhansu']},
      'Đã vô hiệu hóa tài khoản ${n['tennhansu']}',
    );
  }

  /// Kích hoạt lại tài khoản đã bị vô hiệu hóa (trở về trạng thái hoạt động).
  Future<void> _activate(Map<String, dynamic> n) async {
    await _call(
      'ad_kichhoat_nhansu',
      {'p_manhansu': n['manhansu']},
      'Đã kích hoạt lại tài khoản ${n['tennhansu']}',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Quản lý tài khoản'),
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
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add),
        label: const Text('Thêm tài khoản'),
        onPressed: _addAccount,
      ),
      body: _body(),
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
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        itemCount: _all.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final n = _all[i];
          final name = '${n['tennhansu']}'.trim();
          final role = n['vaitro'] as String?;
          final off = n['trangthai'] == 'vo_hieu'; // tài khoản đã bị vô hiệu hóa
          return Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppStyle.radius),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: off ? AppStyle.soft : AppStyle.primary,
                  child: Text(
                    name.isEmpty ? '?' : name[0].toUpperCase(),
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                              color: AppStyle.ink)),
                      const SizedBox(height: 2),
                      Text(
                          '${n['sdt']} · ${_roleName(role)}${off ? ' · Vô hiệu' : ''}',
                          style: TextStyle(
                              color: off ? AppStyle.danger : AppStyle.soft)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: AppStyle.soft),
                  onSelected: (v) {
                    if (v == 'role') _changeRole(n);
                    if (v == 'disable') _disable(n);
                    if (v == 'activate') _activate(n);
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                        value: 'role', child: Text('Đổi vai trò')),
                    // Không vô hiệu hóa admin (kể cả chính mình)
                    if (role != 'admin' && off)
                      const PopupMenuItem(
                          value: 'activate', child: Text('Kích hoạt lại')),
                    if (role != 'admin' && !off)
                      const PopupMenuItem(
                          value: 'disable',
                          child: Text('Vô hiệu hóa',
                              style: TextStyle(color: AppStyle.danger))),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}