import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../for_all/fa_app_style.dart';
import '../for_all/fa_app_session.dart';
import '../for_all/fa_widget_nghiphep_passca.dart';

/// Quản lý: xem danh sách nhân viên, sửa lương theo giờ và phụ cấp mặc định
/// của từng nhân viên. Admin dùng trang Quản lý nhân sự (ad_accounts_page.dart).
class StaffListPage extends StatefulWidget {
  /// true khi quản lý mở trang: hiện nút "Gửi yêu cầu xóa" ở chi tiết nhân viên.
  final bool canRequestDelete;

  const StaffListPage({super.key, this.canRequestDelete = false});

  @override
  State<StaffListPage> createState() => _StaffListPageState();
}

class _StaffListPageState extends State<StaffListPage> {
  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _error;
  String _q = '';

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

  Future<void> _requestDelete(Map<String, dynamic> n) async {
    final ctl = TextEditingController();
    String? err;
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Yêu cầu xóa ${n['tennhansu']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Yêu cầu sẽ gửi đến admin. Khi admin đồng ý, tài khoản bị vô hiệu hóa (chỉ còn xem được phiếu lương, dữ liệu được giữ).',
                style: TextStyle(fontSize: 13, color: AppStyle.soft),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctl,
                autofocus: true,
                minLines: 2,
                maxLines: 4,
                maxLength: 300,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  hintText: 'Lý do xóa',
                  errorText: err,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppStyle.danger),
              onPressed: () {
                if (ctl.text.trim().length < 5) {
                  setD(() => err = 'Lý do tối thiểu 5 ký tự');
                  return;
                }
                Navigator.pop(ctx, ctl.text.trim());
              },
              child: const Text('Gửi admin'),
            ),
          ],
        ),
      ),
    );
    ctl.dispose();
    if (reason == null || !mounted) return;
    try {
      await Supabase.instance.client.rpc('ql_gui_yeucau_xoa', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_manhansu': n['manhansu'],
        'p_lydo': reason,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã gửi yêu cầu xóa cho admin')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errText(e))));
      }
    }
  }

  /// Mở hộp thoại sửa lương, lưu xong thì tải lại danh sách.
  Future<void> _suaLuong(Map<String, dynamic> n) async {
    final daLuu = await suaLuongNhanVien(context, n);
    if (daLuu && mounted) _load();
  }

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
      isScrollControlled: true, // đủ chỗ cho các nút trên màn hình nhỏ
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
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
              row('Vai trò', _roleName(n['vaitro'] as String?)),
              row('Giới tính', '${n['gioitinh'] ?? '-'}'),
              row('Số điện thoại', '${n['sdt']}'),
              if (n['vaitro'] != 'admin') ...[
                row('Lương theo giờ', '${vnd(n['luongtheogio'] as num)} đ'),
                row('Phụ cấp', '${vnd(n['phucap'] as num)} đ/tuần'),
              ],
              row('Ngày vào làm', ngayVN('${n['ngayvaolam']}')),
              if (n['ngaybonhiem'] != null)
                row('Ngày bổ nhiệm', ngayVN('${n['ngaybonhiem']}')),
              if (n['trangthai'] == 'vo_hieu')
                row('Trạng thái', 'Đã vô hiệu hóa'),
              if (n['trangthai'] != 'vo_hieu' && n['ngay_cuoi_lam'] != null)
                row('Làm việc đến', '${ngayVN('${n['ngay_cuoi_lam']}')} (sau đó vô hiệu)'),
              if (n['vaitro'] == 'nhan_vien') ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: AppStyle.primary),
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      _suaLuong(n);
                    },
                    icon: const Icon(Icons.payments_outlined),
                    label: const Text('Sửa lương và phụ cấp'),
                  ),
                ),
              ],
              if (widget.canRequestDelete &&
                  n['vaitro'] == 'nhan_vien' &&
                  n['trangthai'] != 'vo_hieu') ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: AppStyle.danger,
                        side: const BorderSide(color: AppStyle.danger)),
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      _requestDelete(n);
                    },
                    icon: const Icon(Icons.person_remove_outlined),
                    label: const Text('Gửi yêu cầu xóa'),
                  ),
                ),
              ],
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
        title: const Text('Nhân viên'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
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
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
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
        child: Text('Không có nhân viên nào',
            style: TextStyle(color: AppStyle.soft)),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final n = list[i];
          final isManager = n['vaitro'] == 'quan_ly' || n['vaitro'] == 'admin';
          final name = '${n['tennhansu']}'.trim();
          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppStyle.radius),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppStyle.radius),
              onTap: () => _showDetail(n),
              child: Padding(
                padding: const EdgeInsets.all(12),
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
                          Text(
                              '${n['sdt']}${n['trangthai'] == 'vo_hieu' ? ' · Vô hiệu' : ''}',
                              style: TextStyle(
                                  color: n['trangthai'] == 'vo_hieu'
                                      ? AppStyle.danger
                                      : AppStyle.soft)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isManager
                            ? AppStyle.primary
                            : AppStyle.background,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _roleName(n['vaitro'] as String?),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isManager ? Colors.white : AppStyle.primary,
                        ),
                      ),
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

/// Sửa lương theo giờ và phụ cấp mặc định (chỉ với nhân viên, server cũng
/// kiểm tra lại). Thưởng, phạt và trạng thái trả lương của từng tuần vẫn
/// nằm ở trang Bảng lương.
///
/// Dùng chung cho trang Nhân viên (quản lý) và Quản lý nhân sự (admin).
/// Trả về true nếu đã lưu, để trang gọi hàm tải lại danh sách.
Future<bool> suaLuongNhanVien(
    BuildContext context, Map<String, dynamic> n) async {
  final luongCtl = TextEditingController(
      text: '${((n['luongtheogio'] as num?) ?? 0).round()}');
  final phucapCtl =
      TextEditingController(text: '${((n['phucap'] as num?) ?? 0).round()}');
  final formKey = GlobalKey<FormState>();
  String? soKhongAm(String? v) {
    final x = num.tryParse((v ?? '').trim());
    return (x == null || x < 0) ? 'Số không hợp lệ' : null;
  }

  // Lương giờ bằng 0 thì nhân viên không chấm công, không được xếp ca
  String? soDuong(String? v) {
    final x = num.tryParse((v ?? '').trim());
    return (x == null || x <= 0) ? 'Lương theo giờ phải lớn hơn 0' : null;
  }

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Lương của ${n['tennhansu']}'),
      content: SingleChildScrollView(
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: luongCtl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Lương theo giờ',
                    helperText: 'Ca đã chấm công giữ mức lương cũ',
                    helperMaxLines: 2,
                    suffixText: 'đ/giờ'),
                validator: soDuong,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: phucapCtl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Phụ cấp mặc định mỗi tuần',
                    helperText: 'Áp dụng từ tuần này. Các tuần trước giữ mức cũ',
                    helperMaxLines: 3,
                    suffixText: 'đ'),
                validator: soKhongAm,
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
          child: const Text('Lưu'),
        ),
      ],
    ),
  );
  if (ok != true) return false; // bấm Hủy

  try {
    await callRpc('ql_dat_luong', {
      'p_manhansu': n['manhansu'],
      'p_luongtheogio': num.parse(luongCtl.text.trim()),
      'p_phucap': num.parse(phucapCtl.text.trim()),
    });
    if (context.mounted) {
      showMsg(context, 'Đã lưu lương của ${n['tennhansu']}');
    }
    return true;
  } catch (e) {
    if (context.mounted) showMsg(context, errText(e));
    return false;
  }
}
