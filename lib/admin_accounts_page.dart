// lib/admin_accounts_page.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';

/// Admin: quản lý tài khoản (thêm, đổi vai trò).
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
    final pass = TextEditingController();
    final wage = TextEditingController(text: '0');
    String gender = 'Nam';
    String role = 'nhan_vien';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Thêm tài khoản'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Họ tên'),
                ),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'Số điện thoại (10 số)'),
                ),
                TextField(
                  controller: pass,
                  decoration: const InputDecoration(
                      labelText: 'Mật khẩu (từ 6 ký tự)'),
                ),
                TextField(
                  controller: wage,
                  keyboardType: TextInputType.number,
                  decoration:
                  const InputDecoration(labelText: 'Lương theo giờ (đ)'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: gender,
                  decoration: const InputDecoration(labelText: 'Giới tính'),
                  items: const [
                    DropdownMenuItem(value: 'Nam', child: Text('Nam')),
                    DropdownMenuItem(value: 'Nữ', child: Text('Nữ')),
                  ],
                  onChanged: (v) => setS(() => gender = v ?? 'Nam'),
                ),
                DropdownButtonFormField<String>(
                  value: role,
                  decoration: const InputDecoration(labelText: 'Vai trò'),
                  items: [
                    for (final r in _roles)
                      DropdownMenuItem(value: r, child: Text(_roleName(r))),
                  ],
                  onChanged: (v) => setS(() => role = v ?? 'nhan_vien'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Thêm'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      await _call(
        'ad_them_nhansu',
        {
          'p_ten': name.text.trim(),
          'p_gioitinh': gender,
          'p_sdt_moi': phone.text.trim(),
          'p_matkhau': pass.text,
          'p_vaitro': role,
          'p_luongtheogio': num.tryParse(wage.text.trim()) ?? 0,
        },
        'Đã thêm tài khoản',
      );
    }
    name.dispose();
    phone.dispose();
    pass.dispose();
    wage.dispose();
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
                  backgroundColor: AppStyle.primary,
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
                      Text('${n['sdt']} · ${_roleName(role)}',
                          style: const TextStyle(color: AppStyle.soft)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: AppStyle.soft),
                  onSelected: (v) {
                    if (v == 'role') _changeRole(n);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'role', child: Text('Đổi vai trò')),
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