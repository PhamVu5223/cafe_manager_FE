// lib/admin_password_requests_page.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';

/// Admin: xử lý yêu cầu cấp lại mật khẩu (quên mật khẩu).
/// Đây là cách duy nhất admin đặt mật khẩu cho người khác: chỉ khi họ gửi yêu cầu.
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

  String _roleName(String? r) => r == 'quan_ly' ? 'Quản lý' : 'Nhân viên';

  /// 8 ký tự, bỏ các ký tự dễ nhầm (0/O, 1/l/I)
  String _randomPw() {
    const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(8, (_) => chars[r.nextInt(chars.length)]).join();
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

  Future<bool> _process(
      Map<String, dynamic> y, {required bool reject, String? pw}) async {
    try {
      await Supabase.instance.client.rpc('ad_xuly_yeucau_matkhau', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_mayeucau': y['mayeucau'],
        'p_tuchoi': reject,
        'p_matkhau_tam': pw,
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

  Future<void> _issue(Map<String, dynamic> y) async {
    final ctl = TextEditingController(text: _randomPw());
    final pw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cấp mật khẩu tạm cho ${y['ten']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nhân sự sẽ phải đổi mật khẩu này ngay lần đăng nhập đầu tiên.',
              style: TextStyle(fontSize: 13, color: AppStyle.soft),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              decoration: const InputDecoration(
                labelText: 'Mật khẩu tạm (từ 6 ký tự)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
            onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
            child: const Text('Cấp mật khẩu'),
          ),
        ],
      ),
    );
    if (pw == null) return;
    final ok = await _process(y, reject: false, pw: pw);
    if (ok && mounted) _showIssued(y, pw);
  }

  void _showIssued(Map<String, dynamic> y, String pw) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Đã cấp mật khẩu tạm'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Gửi mật khẩu này cho ${y['ten']} (${y['sdt']}):'),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppStyle.background,
                borderRadius: BorderRadius.circular(AppStyle.radius),
              ),
              child: SelectableText(pw,
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                      color: AppStyle.ink)),
            ),
            const SizedBox(height: 10),
            const Text(
              'Mật khẩu chỉ hiện một lần này. Người nhận sẽ phải đổi khi đăng nhập.',
              style: TextStyle(fontSize: 12, color: AppStyle.soft),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: pw));
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Đã sao chép')));
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Sao chép'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đã gửi, đóng'),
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
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: AppStyle.primary),
                    onPressed: () => _issue(y),
                    icon: const Icon(Icons.key, size: 18),
                    label: const Text('Cấp mật khẩu tạm'),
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