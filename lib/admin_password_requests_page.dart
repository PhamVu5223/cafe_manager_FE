// lib/admin_password_requests_page.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';

/// Admin: xử lý yêu cầu cấp lại mật khẩu (quên mật khẩu).
/// Đây là cách duy nhất admin đặt lại mật khẩu cho người khác: chỉ khi họ gửi yêu cầu,
/// và luôn về mật khẩu mặc định 123456.
class AdminPasswordRequestsPage extends StatefulWidget {
  const AdminPasswordRequestsPage({super.key});

  @override
  State<AdminPasswordRequestsPage> createState() =>
      _AdminPasswordRequestsPageState();
}

class _AdminPasswordRequestsPageState extends State<AdminPasswordRequestsPage> {
  static const _amber = Color(0xFFFFB74D);
  static const _green = Color(0xFF2E7D32);

  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  String _when(dynamic iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '';
    return '${_two(d.day)}/${_two(d.month)} ${_two(d.hour)}:${_two(d.minute)}';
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
        'ad_ds_yeucau_matkhau',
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

  Future<bool> _process(Map<String, dynamic> y, {required bool reject}) async {
    try {
      await Supabase.instance.client.rpc('ad_xuly_yeucau_matkhau', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_mayeucau': y['mayeucau'],
        'p_tuchoi': reject,
      });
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

  static const _defaultPw = '123456';

  Future<void> _issue(Map<String, dynamic> y) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cấp lại mật khẩu cho ${y['ten']}?'),
        content: const Text(
          'Mật khẩu sẽ được đặt lại về mặc định $_defaultPw. '
              'Người dùng phải đổi mật khẩu ngay ở lần đăng nhập kế tiếp.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cấp lại'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    final ok = await _process(y, reject: false);
    if (ok && mounted) _showIssued(y);
  }

  void _showIssued(Map<String, dynamic> y) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đã cấp lại mật khẩu'),
        content: Text(
          'Báo cho ${y['ten']} (${y['sdt']}) đăng nhập bằng mật khẩu '
              '$_defaultPw. Họ sẽ được yêu cầu đổi mật khẩu ngay.',
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  Future<void> _reject(Map<String, dynamic> y) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Từ chối yêu cầu?'),
        content: Text('Từ chối yêu cầu của ${y['ten']}? Mật khẩu của họ giữ nguyên.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Từ chối'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    final ok = await _process(y, reject: true);
    if (ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Đã từ chối yêu cầu')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Yêu cầu mật khẩu'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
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
    if (_all.isEmpty) {
      return const Center(
        child: Text('Chưa có yêu cầu nào',
            style: TextStyle(color: AppStyle.soft)),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: _all.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _card(_all[i]),
          ),
        ),
      ),
    );
  }

  Widget _statusChip(String st) {
    String text;
    Color color;
    switch (st) {
      case 'da_xu_ly':
        text = 'Đã cấp';
        color = _green;
        break;
      case 'tu_choi':
        text = 'Đã từ chối';
        color = AppStyle.soft;
        break;
      default:
        text = 'Chờ xử lý';
        color = const Color(0xFFE65100);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }

  Widget _card(Map<String, dynamic> y) {
    final st = '${y['trangthai']}';
    final pending = st == 'cho_xu_ly';
    final ghichu = '${y['ghichu'] ?? ''}'.trim();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppStyle.radius),
        border: pending ? Border.all(color: _amber, width: 1.5) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${y['ten']}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: AppStyle.ink)),
              ),
              _statusChip(st),
            ],
          ),
          const SizedBox(height: 2),
          Text(
              '${y['sdt']} · ${_roleName(y['vaitro'] as String?)} · ${_when(y['ngaygui'])}',
              style: const TextStyle(fontSize: 12, color: AppStyle.soft)),
          if (ghichu.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Ghi chú: $ghichu',
                style: const TextStyle(fontSize: 13, color: AppStyle.ink)),
          ],
          if (pending) ...[
            const SizedBox(height: 6),
            const Text(
              'Hãy xác minh đúng người (gọi điện hoặc gặp trực tiếp) trước khi cấp mật khẩu.',
              style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: AppStyle.soft),
            ),
            // Tài khoản đã đăng ký email thì tự đặt lại qua email: admin không cấp 123456 được nữa
            if (y['co_email'] == true)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Tài khoản này đã đăng ký email nên tự đặt lại mật khẩu bằng mã gửi về email. '
                      'Admin chỉ có thể từ chối yêu cầu này.',
                  style: TextStyle(fontSize: 12, color: AppStyle.danger),
                ),
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: AppStyle.primary),
                    onPressed: y['co_email'] == true ? null : () => _issue(y),
                    icon: const Icon(Icons.key, size: 18),
                    label: const Text('Cấp lại mật khẩu 123456'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: AppStyle.danger),
                  onPressed: () => _reject(y),
                  child: const Text('Từ chối'),
                ),
              ],
            ),
          ] else if (y['ngayxuly'] != null) ...[
            const SizedBox(height: 6),
            Text('Xử lý lúc ${_when(y['ngayxuly'])}',
                style: const TextStyle(fontSize: 12, color: AppStyle.soft)),
          ],
        ],
      ),
    );
  }
}