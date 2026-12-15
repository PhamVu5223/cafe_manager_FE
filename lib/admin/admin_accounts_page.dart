import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../for_all/app_style.dart';
import '../for_all/AppSession.dart';
import 'disable_dialog.dart';

class AdminAccountsPage extends StatefulWidget {
  const AdminAccountsPage({super.key});

  @override
  State<AdminAccountsPage> createState() => _AdminAccountsPageState();
}

class _AdminAccountsPageState extends State<AdminAccountsPage> {
  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _error;
  String _q = '';

  // Chỉ 1 admin duy nhất trong hệ thống -> không cho đổi vai trò thành
  // admin qua màn hình này.
  static const _roles = ['quan_ly', 'nhan_vien'];
  static const _defaultPw = '123456';

  // Danh sách vai trò (công việc, do admin tự đặt - Trưởng ca, Thử việc...)
  // ở trang "Cài đặt vai trò", tải 1 lần khi cần mở hộp thoại đổi vai trò
  // - KHÔNG phải vai trò hệ thống (phân quyền, cố định, đổi mục bên trên).
  List<Map<String, dynamic>>? _dsPhanLoai;
  Future<List<Map<String, dynamic>>> _layDsPhanLoai() async {
    if (_dsPhanLoai != null) return _dsPhanLoai!;
    final res = await Supabase.instance.client.rpc(
      'ad_ds_phanloai',
      params: {'p_sdt': AppSession.sdt, 'p_password': AppSession.password},
    );
    _dsPhanLoai = (res as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return _dsPhanLoai!;
  }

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
    // Phòng xa: tài khoản admin không đổi vai trò qua đây (nút này cũng
    // không hiện cho admin, nhưng chặn lại ở đây cho chắc).
    if (n['vaitro'] == 'admin') return;

    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Đổi vai trò hệ thống: ${n['tennhansu']}'),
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
      'Đã đổi vai trò hệ thống thành ${_roleName(picked)}',
    );
  }

  /// Đổi vai trò (công việc, do admin tự đặt ở trang "Cài đặt vai trò":
  /// Trưởng ca, Thử việc...) - khác với vai trò HỆ THỐNG ở trên (dùng để
  /// phân quyền, cố định admin/quản lý/nhân viên). Gán vai trò có phụ cấp
  /// sẽ tự đặt lại phụ cấp của người này theo đúng vai trò (ad_gan_phanloai).
  Future<void> _changePhanLoai(Map<String, dynamic> n) async {
    List<Map<String, dynamic>> ds;
    try {
      ds = await _layDsPhanLoai();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errText(e))));
      }
      return;
    }
    if (!mounted) return;

    final picked = await showDialog<Object?>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Đổi vai trò: ${n['tennhansu']}'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, const Object()), // đánh dấu "bỏ phân loại"
            child: Row(
              children: [
                Icon(
                  n['maphanloai'] == null
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: AppStyle.primary,
                ),
                const SizedBox(width: 10),
                const Text('Không có'),
              ],
            ),
          ),
          for (final p in ds)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, p['maphanloai']),
              child: Row(
                children: [
                  Icon(
                    n['maphanloai'] == p['maphanloai']
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: AppStyle.primary,
                  ),
                  const SizedBox(width: 10),
                  Text('${p['ten']}'),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked == null) return; // bấm ra ngoài, không chọn gì
    final maMoi = picked is int ? picked : null; // Object() nghĩa là "bỏ phân loại"
    if (maMoi == n['maphanloai']) return;
    await _call(
      'ad_gan_phanloai',
      {'p_manhansu': n['manhansu'], 'p_maphanloai': maMoi},
      maMoi == null
          ? 'Đã bỏ vai trò của ${n['tennhansu']}'
          : 'Đã đổi vai trò cho ${n['tennhansu']}',
    );
  }

  Future<void> _addAccount() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final luong = TextEditingController(text: '0');
    final phucap = TextEditingController(text: '0');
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
                const SizedBox(height: 8),
                TextFormField(
                  controller: luong,
                  keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Lương theo giờ (đ/giờ)'),
                  validator: (v) {
                    final x = double.tryParse((v ?? '').trim());
                    if (x == null) return 'Nhập một số';
                    if (x < 0) return 'Không được âm';
                    return null;
                  },
                ),
                TextFormField(
                  controller: phucap,
                  keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
                  decoration:
                  const InputDecoration(labelText: 'Phụ cấp (đ)'),
                  validator: (v) {
                    final x = double.tryParse((v ?? '').trim());
                    if (x == null) return 'Nhập một số';
                    if (x < 0) return 'Không được âm';
                    return null;
                  },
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
          'p_luongtheogio': double.tryParse(luong.text.trim()) ?? 0,
          'p_phucap': double.tryParse(phucap.text.trim()) ?? 0,
        },
        'Đã thêm tài khoản (mật khẩu mặc định $_defaultPw)',
      );
    }
    name.dispose();
    phone.dispose();
    luong.dispose();
    phucap.dispose();
  }

  /// "Xóa" tài khoản = VÔ HIỆU HÓA (xóa mềm): không xóa dữ liệu nào.
  /// Admin chọn vô hiệu ngay hoặc HẸN đến hết một ngày (ví dụ hết tuần làm việc).
  /// Người bị vô hiệu vẫn đăng nhập được nhưng chỉ xem được phiếu lương. Có thể kích hoạt lại.
  Future<void> _disable(Map<String, dynamic> n) async {
    final c = await showDisableDialog(context,
        name: '${n['tennhansu']}', phone: '${n['sdt']}');
    if (c == null) return;
    await _call(
      'ad_vohieu_nhansu',
      {
        'p_manhansu': n['manhansu'],
        if (c.iso != null) 'p_ngay_cuoi': c.iso,
      },
      c.iso == null
          ? 'Đã vô hiệu hóa tài khoản ${n['tennhansu']}'
          : 'Đã hẹn vô hiệu hóa ${n['tennhansu']} sau ngày ${ngayVN(c.iso!)}',
    );
  }

  /// Hủy lịch hẹn vô hiệu hóa: nhân sự tiếp tục làm việc bình thường.
  Future<void> _cancelSchedule(Map<String, dynamic> n) async {
    await _call(
      'ad_huy_hen_vohieu',
      {'p_manhansu': n['manhansu']},
      'Đã hủy hẹn vô hiệu hóa ${n['tennhansu']}',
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

  /// Xem chi tiết 1 nhân sự (gộp từ staff_list_page.dart cũ).
  void _showDetail(Map<String, dynamic> n) {
    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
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

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${n['tennhansu']}',
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppStyle.primary)),
              const SizedBox(height: 8),
              row('Mã nhân sự', '${n['manhansu']}'),
              row('Vai trò hệ thống', _roleName(n['vaitro'] as String?)),
              if (n['ten_phanloai'] != null)
                row('Vai trò', '${n['ten_phanloai']}'),
              row('Giới tính', '${n['gioitinh'] ?? '-'}'),
              row('Số điện thoại', '${n['sdt']}'),
              if (n['vaitro'] != 'admin') ...[
                row('Lương theo giờ', '${vnd(n['luongtheogio'] as num)} đ'),
                row('Phụ cấp', '${vnd(n['phucap'] as num)} đ'),
              ],
              row('Ngày vào làm', ngayVN('${n['ngayvaolam']}')),
              if (n['ngaybonhiem'] != null)
                row('Ngày bổ nhiệm', ngayVN('${n['ngaybonhiem']}')),
              if (n['trangthai'] == 'vo_hieu')
                row('Trạng thái', 'Đã vô hiệu hóa'),
              if (n['trangthai'] != 'vo_hieu' && n['ngay_cuoi_lam'] != null)
                row('Làm việc đến',
                    '${ngayVN('${n['ngay_cuoi_lam']}')} (sau đó vô hiệu)'),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = q.isEmpty
        ? _all
        : _all
        .where((n) =>
    '${n['tennhansu']}'.toLowerCase().contains(q) ||
        '${n['sdt']}'.contains(q))
        .toList();

    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Nhân sự'),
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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: 'Tìm theo tên hoặc số điện thoại',
                prefixIcon: const Icon(Icons.search, color: AppStyle.soft),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppStyle.radius),
                  borderSide: const BorderSide(color: AppStyle.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppStyle.radius),
                  borderSide: const BorderSide(color: AppStyle.line),
                ),
              ),
            ),
          ),
          Expanded(child: _body(list)),
        ],
      ),
    );
  }

  Widget _body(List<Map<String, dynamic>> list) {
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
    if (list.isEmpty) {
      return const Center(
        child: Text('Không có nhân sự nào',
            style: TextStyle(color: AppStyle.soft)),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final n = list[i];
          final name = '${n['tennhansu']}'.trim();
          final role = n['vaitro'] as String?;
          final off = n['trangthai'] == 'vo_hieu'; // tài khoản đã bị vô hiệu hóa
          final hen = n['ngay_cuoi_lam']; // đã hẹn vô hiệu hóa sau ngày này (hoặc null)
          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppStyle.radius),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppStyle.radius),
              onTap: () => _showDetail(n),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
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
                              '${n['sdt']} · ${_roleName(role)}${off ? ' · Vô hiệu' : ''}'
                                  '${(!off && hen != null) ? '\nLàm đến hết ${ngayVN('$hen')}, sau đó vô hiệu' : ''}',
                              style: TextStyle(
                                  color: (off || hen != null)
                                      ? AppStyle.danger
                                      : AppStyle.soft)),
                        ],
                      ),
                    ),
                    // Hệ thống chỉ có 1 admin: tài khoản admin (kể cả
                    // chính mình) không có nút thao tác nào ở đây.
                    if (role == 'admin')
                      const SizedBox(width: 48)
                    else
                      PopupMenuButton<String>(
                        icon:
                        const Icon(Icons.more_vert, color: AppStyle.soft),
                        onSelected: (v) {
                          if (v == 'role') _changeRole(n);
                          if (v == 'phanloai') _changePhanLoai(n);
                          if (v == 'disable') _disable(n);
                          if (v == 'activate') _activate(n);
                          if (v == 'cancel_hen') _cancelSchedule(n);
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                              value: 'role', child: Text('Đổi vai trò hệ thống')),
                          const PopupMenuItem(
                              value: 'phanloai',
                              child: Text('Đổi vai trò')),
                          if (off)
                            const PopupMenuItem(
                                value: 'activate',
                                child: Text('Kích hoạt lại')),
                          if (!off && hen != null)
                            const PopupMenuItem(
                                value: 'cancel_hen',
                                child: Text('Hủy hẹn vô hiệu hóa')),
                          if (!off)
                            PopupMenuItem(
                                value: 'disable',
                                child: Text(
                                    hen == null
                                        ? 'Vô hiệu hóa'
                                        : 'Đổi ngày vô hiệu hóa',
                                    style: const TextStyle(
                                        color: AppStyle.danger))),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}