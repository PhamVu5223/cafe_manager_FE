import 'package:flutter/material.dart';

import '../for_all/fa_app_style.dart';
import '../for_all/fa_app_session.dart';
import '../for_all/fa_widget_nghiphep_passca.dart';

class AdminPhanLoaiPage extends StatefulWidget {
  const AdminPhanLoaiPage({super.key});

  @override
  State<AdminPhanLoaiPage> createState() => _AdminPhanLoaiPageState();
}

class _AdminPhanLoaiPageState extends State<AdminPhanLoaiPage> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _ds = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await callRpc('ad_ds_phanloai');
      if (!mounted) return;
      setState(() => _ds = asList(res));
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _themHoacSua({Map<String, dynamic>? old}) async {
    final tenCtl = TextEditingController(text: '${old?['ten'] ?? ''}');
    final phucapCtl =
    TextEditingController(text: '${(old?['phucap'] as num?)?.round() ?? 0}');
    final ghichuCtl = TextEditingController(text: '${old?['ghichu'] ?? ''}');
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(old == null ? 'Thêm vai trò' : 'Sửa vai trò'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: tenCtl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Tên vai trò'),
                validator: (v) =>
                (v ?? '').trim().length < 2 ? 'Nhập tên (tối thiểu 2 ký tự)' : null,
              ),
              TextFormField(
                controller: phucapCtl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Phụ cấp', suffixText: 'đ'),
                validator: (v) {
                  final x = num.tryParse((v ?? '').trim());
                  return (x == null || x < 0) ? 'Số không hợp lệ' : null;
                },
              ),
              TextFormField(
                controller: ghichuCtl,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'Ghi chú (tùy chọn)'),
              ),
              if (old != null && (old['so_nguoi'] as num? ?? 0) > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Đang có ${old['so_nguoi']} nhân sự giữ vai trò này - sửa phụ '
                        'cấp sẽ tự áp dụng cho tất cả họ.',
                    style: const TextStyle(fontSize: 12, color: AppStyle.soft),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await callRpc('ad_luu_phanloai', {
        'p_maphanloai': old?['maphanloai'],
        'p_ten': tenCtl.text.trim(),
        'p_phucap': num.parse(phucapCtl.text),
        'p_ghichu': ghichuCtl.text.trim(),
      });
      if (!mounted) return;
      showMsg(context, old == null ? 'Đã thêm vai trò' : 'Đã lưu thay đổi');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  // Sửa phụ cấp của 1 trong 2 dòng CỐ ĐỊNH "Nhân viên"/"Quản lý" (vai trò
  // hệ thống) - không có tên/ghi chú để sửa, chỉ có phụ cấp.
  Future<void> _suaPhucapCoBan(Map<String, dynamic> p) async {
    final phucapCtl =
    TextEditingController(text: '${(p['phucap'] as num).round()}');
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Phụ cấp mặc định: ${p['ten']}'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Áp dụng cho ${p['so_nguoi']} người đang mang vai trò hệ thống '
                    '"${p['ten']}" và chưa có vai trò riêng nào khác.',
                style: const TextStyle(fontSize: 12, color: AppStyle.soft),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: phucapCtl,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Phụ cấp', suffixText: 'đ'),
                validator: (v) {
                  final x = num.tryParse((v ?? '').trim());
                  return (x == null || x < 0) ? 'Số không hợp lệ' : null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await callRpc('ad_luu_phucap_vaitro', {
        'p_vaitro': p['vaitro_hethong'],
        'p_phucap': num.parse(phucapCtl.text),
      });
      if (!mounted) return;
      showMsg(context, 'Đã lưu phụ cấp cho "${p['ten']}"');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  Future<void> _xoa(Map<String, dynamic> p) async {
    final sure = await confirmDialog(
      context,
      title: 'Xóa vai trò?',
      message: 'Xóa vai trò "${p['ten']}". Không thể hoàn tác.',
      okText: 'Xóa',
      danger: true,
    );
    if (!sure) return;
    try {
      await callRpc('ad_xoa_phanloai', {'p_maphanloai': p['maphanloai']});
      if (!mounted) return;
      showMsg(context, 'Đã xóa vai trò "${p['ten']}"');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Cài đặt vai trò'),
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
        icon: const Icon(Icons.add),
        label: const Text('Thêm vai trò'),
        onPressed: () => _themHoacSua(),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(_error!, _load)
          : _body(),
    );
  }

  Widget _body() {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
        children: [
          const InfoBanner(
              'Vai trò ở đây chỉ là nhãn + mức phụ cấp đi kèm (ví dụ Trưởng ca, '
                  'Thử việc, Chính thức, Quản lý...), KHÔNG liên quan vai trò hệ '
                  'thống dùng để phân quyền (đổi ở trang Nhân sự, mục "Đổi vai trò '
                  'hệ thống") - đặt tên trùng cũng không sao vì 2 cái độc lập nhau. '
                  'Gán vai trò cho từng người cũng ở trang Nhân sự.'),
          const SizedBox(height: 10),
          if (_ds.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: EmptyNote('Chưa có vai trò nào'),
            ),
          for (final p in _ds) _vaiTroRow(p),
        ],
      ),
    );
  }

  Widget _vaiTroRow(Map<String, dynamic> p) {
    final coBan = p['coban'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: coBan ? const Color(0xFFF3ECE6) : Colors.white,
        borderRadius: BorderRadius.circular(AppStyle.radius),
        border: Border.all(color: coBan ? AppStyle.primary : AppStyle.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('${p['ten']}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: AppStyle.ink)),
                    if (coBan) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppStyle.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text('Cốt lõi',
                            style: TextStyle(fontSize: 10, color: Colors.white)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                    'Phụ cấp ${vnd(p['phucap'] as num)} đ · '
                        '${p['so_nguoi']} người đang giữ',
                    style: const TextStyle(color: AppStyle.soft)),
                if ('${p['ghichu'] ?? ''}'.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('${p['ghichu']}',
                        style: const TextStyle(fontSize: 12, color: AppStyle.soft)),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Sửa',
            icon: const Icon(Icons.edit_outlined, color: AppStyle.primary),
            onPressed: () => coBan ? _suaPhucapCoBan(p) : _themHoacSua(old: p),
          ),
          // 2 vai trò cốt lõi (Nhân viên/Quản lý) không được xóa.
          if (!coBan)
            IconButton(
              tooltip: 'Xóa',
              icon: const Icon(Icons.delete_outline, color: AppStyle.danger),
              onPressed: () => _xoa(p),
            ),
        ],
      ),
    );
  }
}