import 'package:flutter/material.dart';

import '../admin/ad_chon_thoi_diem_vo_hieu_hoa.dart';
import '../for_all/fa_app_style.dart';
import '../for_all/fa_app_session.dart';
import '../for_all/fa_widget_nghiphep_passca.dart';

/// Danh sách nhân sự, dùng chung cho quản lý và admin.
///
/// - Cả hai: xem danh sách, tìm kiếm, xem chi tiết, sửa lương và phụ cấp.
/// - Quản lý (laAdmin = false): gửi yêu cầu xóa nhân viên cho admin.
/// - Admin (laAdmin = true): thêm tài khoản, đổi vai trò, vô hiệu hóa,
///   hủy hẹn vô hiệu hóa, kích hoạt lại.
///
/// Số điện thoại chỉ hiện ở màn hình chi tiết, không hiện ở danh sách.
/// Server vẫn tự kiểm tra vai trò ở từng hàm, giao diện chỉ ẩn bớt nút.
class StaffListPage extends StatefulWidget {
  /// true khi admin mở trang (menu "Quản lý nhân sự").
  final bool laAdmin;

  const StaffListPage({super.key, this.laAdmin = false});

  @override
  State<StaffListPage> createState() => _StaffListPageState();
}

class _StaffListPageState extends State<StaffListPage> {
  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _error;
  String _q = '';

  // Chỉ 1 admin duy nhất trong hệ thống
  static const _roles = ['quan_ly', 'nhan_vien'];

  bool get _admin => widget.laAdmin;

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
      final res = await callRpc('ql_ds_nhansu');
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

  /// Gọi một hàm trên server, báo kết quả rồi tải lại danh sách.
  Future<bool> _call(String fn, Map<String, dynamic> params, String ok) async {
    try {
      await callRpc(fn, params);
      if (!mounted) return true;
      showMsg(context, ok);
      await _load();
      return true;
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
      return false;
    }
  }

  // =====================================================================
  // DÙNG CHUNG
  // =====================================================================

  /// Mở hộp thoại sửa lương, lưu xong thì tải lại danh sách.
  Future<void> _suaLuong(Map<String, dynamic> n) async {
    final daLuu = await suaLuongNhanVien(context, n);
    if (daLuu && mounted) _load();
  }

  // =====================================================================
  // CHỈ QUẢN LÝ
  // =====================================================================

  /// Quản lý gửi yêu cầu xóa nhân viên cho admin duyệt.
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
      await callRpc('ql_gui_yeucau_xoa', {
        'p_manhansu': n['manhansu'],
        'p_lydo': reason,
      });
      if (mounted) showMsg(context, 'Đã gửi yêu cầu xóa cho admin');
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  // =====================================================================
  // CHỈ ADMIN
  // =====================================================================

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
                  Text(tenVaiTro(r)),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked == null || picked == n['vaitro'] || !mounted) return;
    // Quản lý không đi ca nên server sẽ hủy các ca sắp tới của người này.
    if (picked == 'quan_ly') {
      final sure = await confirmDialog(context,
          title: 'Đổi sang Quản lý?',
          message: 'Các ca sắp tới của ${n['tennhansu']} sẽ bị hủy, '
              'vì quản lý không đi ca.',
          okText: 'Đổi vai trò',
          danger: true);
      if (sure != true) return;
    }
    await _call(
      'ad_doi_vaitro',
      {'p_manhansu': n['manhansu'], 'p_vaitro': picked},
      'Đã đổi vai trò hệ thống thành ${tenVaiTro(picked)}',
    );
  }

  Future<void> _addAccount() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final luong = TextEditingController(); // bắt buộc nhập, phải > 0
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
                    if (x <= 0) return 'Lương theo giờ phải lớn hơn 0';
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
                  'Tài khoản mới là Nhân viên, mật khẩu mặc định $kMatKhauMacDinh. '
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
        'Đã thêm tài khoản (mật khẩu mặc định $kMatKhauMacDinh)',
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

  // =====================================================================
  // CHI TIẾT 1 NHÂN SỰ (số điện thoại chỉ hiện ở đây)
  // =====================================================================

  // Quản lý không nhận số điện thoại trong danh sách (chỉ admin nhận).
  // Bấm vào một người thì mới hỏi server số của đúng người đó.
  Future<void> _openDetail(Map<String, dynamic> n) async {
    var chiTiet = n;
    if (n['sdt'] == null) {
      try {
        final sdt =
            await callRpc('ql_sdt_nhansu', {'p_manhansu': n['manhansu']});
        chiTiet = {...n, 'sdt': sdt ?? '-'};
      } catch (_) {
        chiTiet = {...n, 'sdt': '-'};
      }
      if (!mounted) return;
    }
    _showDetail(chiTiet);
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
              row('Vai trò', tenVaiTro(n['vaitro'] as String?)),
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
                row('Làm việc đến',
                    '${ngayVN('${n['ngay_cuoi_lam']}')} (sau đó vô hiệu)'),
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
              // Quản lý không vô hiệu hóa được, chỉ gửi yêu cầu cho admin
              if (!_admin &&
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

  // =====================================================================
  // GIAO DIỆN
  // =====================================================================

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = q.isEmpty
        ? _all
        : _all
        .where((n) =>
    '${n['tennhansu']}'.toLowerCase().contains(q) ||
        '${n['sdt'] ?? ''}'.contains(q))
        .toList();

    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: Text(_admin ? 'Quản lý nhân sự' : 'Nhân viên'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      floatingActionButton: _admin
          ? FloatingActionButton.extended(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add),
        label: const Text('Thêm tài khoản'),
        onPressed: _addAccount,
      )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: _admin
                    ? 'Tìm theo tên hoặc số điện thoại'
                    : 'Tìm theo tên',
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
        // chừa chỗ cho nút "Thêm tài khoản" của admin
        padding: EdgeInsets.fromLTRB(16, 16, 16, _admin ? 88 : 16),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _item(list[i]),
      ),
    );
  }

  /// Một dòng trong danh sách: tên, trạng thái, nhãn vai trò; admin có thêm
  /// nút ba chấm. Không hiện số điện thoại.
  Widget _item(Map<String, dynamic> n) {
    final name = '${n['tennhansu']}'.trim();
    final role = n['vaitro'] as String?;
    final off = n['trangthai'] == 'vo_hieu'; // tài khoản đã bị vô hiệu hóa
    final hen = n['ngay_cuoi_lam']; // đã hẹn vô hiệu hóa sau ngày này (hoặc null)
    final isManager = role == 'quan_ly' || role == 'admin';
    final trangThai = off
        ? 'Đã vô hiệu hóa'
        : hen != null
        ? 'Làm đến hết ${ngayVN('$hen')}, sau đó vô hiệu'
        : 'Đang làm việc';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppStyle.radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppStyle.radius),
        onTap: () => _openDetail(n),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 10, _admin ? 4 : 12, 10),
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
                    Text(trangThai,
                        style: TextStyle(
                            color: (off || hen != null)
                                ? AppStyle.danger
                                : AppStyle.soft)),
                  ],
                ),
              ),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isManager ? AppStyle.primary : AppStyle.background,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  tenVaiTro(role),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isManager ? Colors.white : AppStyle.primary,
                  ),
                ),
              ),
              if (_admin) _adminMenu(n, role, off, hen),
            ],
          ),
        ),
      ),
    );
  }

  /// Nút ba chấm của admin. Hệ thống chỉ có 1 admin: tài khoản admin
  /// (kể cả chính mình) không có thao tác nào ở đây.
  Widget _adminMenu(
      Map<String, dynamic> n, String? role, bool off, dynamic hen) {
    if (role == 'admin') return const SizedBox(width: 48);
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, color: AppStyle.soft),
      onSelected: (v) {
        if (v == 'role') _changeRole(n);
        if (v == 'luong') _suaLuong(n);
        if (v == 'disable') _disable(n);
        if (v == 'activate') _activate(n);
        if (v == 'cancel_hen') _cancelSchedule(n);
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
            value: 'role', child: Text('Đổi vai trò hệ thống')),
        if (role == 'nhan_vien') // server chỉ cho sửa lương nhân viên
          const PopupMenuItem(
              value: 'luong', child: Text('Sửa lương và phụ cấp')),
        if (off)
          const PopupMenuItem(value: 'activate', child: Text('Kích hoạt lại')),
        if (!off && hen != null)
          const PopupMenuItem(
              value: 'cancel_hen', child: Text('Hủy hẹn vô hiệu hóa')),
        if (!off)
          PopupMenuItem(
              value: 'disable',
              child: Text(hen == null ? 'Vô hiệu hóa' : 'Đổi ngày vô hiệu hóa',
                  style: const TextStyle(color: AppStyle.danger))),
      ],
    );
  }
}

/// Sửa lương theo giờ và phụ cấp mặc định (chỉ với nhân viên, server cũng
/// kiểm tra lại). Thưởng, phạt và trạng thái trả lương của từng tuần vẫn
/// nằm ở trang Bảng lương.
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
