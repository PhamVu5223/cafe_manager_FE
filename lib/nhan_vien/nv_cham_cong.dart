// lib/nhan_vien/nv_cham_cong.dart
//
// CHẤM CÔNG
//   - ChamCongPage   : nhân viên tự bấm "Chấm công vào/ra" cho ca hôm nay.
//   - QlChamCongPage : quản lý/admin xem bảng chấm công toàn bộ nhân viên
//                      theo 1 ngày, chạm vào một dòng để SỬA CÔNG.
// Hàm server: nv_ca_hom_nay, nv_cham_cong_vao, nv_cham_cong_ra,
//             ql_cham_cong_ngay, ql_sua_cham_cong, ql_ds_quen_cham_ra
//             (xem sql/09_cham_cong_va_sua_cong.sql).
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../for_all/fa_app_session.dart';
import '../for_all/fa_app_style.dart';
import '../for_all/fa_widget_nghiphep_passca.dart';

/// 'HH:mm:ss' hoặc 'HH:mm' (giờ Postgres trả về) -> 'HH:mm'
String _gioHienThi(String? gio) {
  if (gio == null || gio.isEmpty) return '--:--';
  final p = gio.split(':');
  return p.length >= 2 ? '${p[0]}:${p[1]}' : gio;
}

String _tenTrangThai(String? tt) {
  switch (tt) {
    case 'dung_gio':
      return 'Đúng giờ';
    case 'di_muon':
      return 'Đi muộn';
    case 've_som':
      return 'Về sớm';
    case 'vang':
      return 'Vắng';
    default:
      return 'Chưa chấm công';
  }
}

Color _mauTrangThai(String? tt) {
  switch (tt) {
    case 'dung_gio':
      return Colors.green;
    case 'di_muon':
    case 've_som':
      return Colors.orange;
    case 'vang':
      return AppStyle.danger;
    default:
      return AppStyle.soft;
  }
}

/// Tên ca hiển thị, dùng chung caName() để mọi màn hình gọi giống nhau.
String _tenCa(String? maca) => caName(maca ?? '');

// =========================================================================
// NHÂN VIÊN: chấm công cho ca hôm nay
// =========================================================================
class ChamCongPage extends StatefulWidget {
  const ChamCongPage({super.key});

  @override
  State<ChamCongPage> createState() => _ChamCongPageState();
}

class _ChamCongPageState extends State<ChamCongPage> {
  List<Map<String, dynamic>> _ds = [];
  bool _loading = true;
  String? _error;
  int? _dangXuLy; // madangky đang gọi lệnh, để khóa nút tránh bấm 2 lần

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
      final res = await Supabase.instance.client.rpc('nv_ca_hom_nay', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
      });
      final ds =
      (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      setState(() => _ds = ds);
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _chamCong(int madangky, String fn) async {
    setState(() => _dangXuLy = madangky);
    try {
      await Supabase.instance.client.rpc(fn, params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_madangky': madangky,
      });
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errText(e))));
      }
    } finally {
      if (mounted) setState(() => _dangXuLy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Chấm công hôm nay'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ListView(children: [
          const SizedBox(height: 60),
          Center(
              child: Text(_error!,
                  style: const TextStyle(color: AppStyle.danger))),
        ])
            : _ds.isEmpty
            ? ListView(children: const [
          SizedBox(height: 80),
          Center(
            child: Text(
              'Hôm nay bạn không có ca nào đã được chốt lịch.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppStyle.soft),
            ),
          ),
        ])
            : ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _ds.length,
          itemBuilder: (_, i) => _theCa(_ds[i]),
        ),
      ),
    );
  }

  Widget _theCa(Map<String, dynamic> c) {
    final madangky = c['madangky'] as int;
    final daVao = c['giovao'] != null;
    final daRa = c['giora'] != null;
    final dangXuLy = _dangXuLy == madangky;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape:
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(_tenCa(c['maca'] as String?),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _mauTrangThai(c['trangthai'] as String?)
                        .withAlpha(31),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _tenTrangThai(c['trangthai'] as String?),
                    style: TextStyle(
                        color: _mauTrangThai(c['trangthai'] as String?),
                        fontWeight: FontWeight.w600,
                        fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Giờ ca: ${_gioHienThi('${c['giobatdau']}')} - ${_gioHienThi('${c['gioketthuc']}')}',
              style: const TextStyle(color: AppStyle.soft, fontSize: 13),
            ),
            if (daVao) ...[
              const SizedBox(height: 2),
              Text(
                'Vào lúc ${_gioHienThi('${c['giovao']}')}'
                    '${daRa ? '  ·  Ra lúc ${_gioHienThi('${c['giora']}')}' : ''}'
                    '${c['sogiolam'] != null ? '  ·  tính ${c['sogiolam']} giờ công' : ''}',
                style: const TextStyle(color: AppStyle.soft, fontSize: 13),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: !daVao
                  ? FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: AppStyle.primary),
                icon: const Icon(Icons.login),
                label: const Text('Chấm công vào'),
                onPressed: dangXuLy
                    ? null
                    : () => _chamCong(madangky, 'nv_cham_cong_vao'),
              )
                  : !daRa
                  ? FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: Colors.orange[700]),
                icon: const Icon(Icons.logout),
                label: const Text('Chấm công ra'),
                onPressed: dangXuLy
                    ? null
                    : () => _chamCong(madangky, 'nv_cham_cong_ra'),
              )
                  : const OutlinedButton(
                onPressed: null,
                child: Text('Đã hoàn tất ca này'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// QUẢN LÝ / ADMIN: xem bảng chấm công toàn bộ nhân viên theo 1 ngày
// =========================================================================
class QlChamCongPage extends StatefulWidget {
  const QlChamCongPage({super.key});

  @override
  State<QlChamCongPage> createState() => _QlChamCongPageState();
}

class _QlChamCongPageState extends State<QlChamCongPage> {
  List<Map<String, dynamic>> _ds = [];
  bool _loading = true;
  String? _error;
  DateTime _ngay = DateTime.now();

  /// Các ca đã qua mà quên chấm công ra (đang bị tính 0 đồng).
  List<Map<String, dynamic>> _quen = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _ngayIso =>
      '${_ngay.year.toString().padLeft(4, '0')}-${_ngay.month.toString().padLeft(2, '0')}-${_ngay.day.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Supabase.instance.client.rpc('ql_cham_cong_ngay', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_ngay': _ngayIso,
      });
      final ds =
      (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final quen = asList(await callRpc('ql_ds_quen_cham_ra'));
      if (!mounted) return;
      setState(() {
        _ds = ds;
        _quen = quen;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _chonNgay() async {
    final chon = await showDatePicker(
      context: context,
      initialDate: _ngay,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (chon != null) {
      setState(() => _ngay = chon);
      _load();
    }
  }

  /// Mở danh sách ca quên chấm công ra; chọn một ca thì nhảy tới ngày đó.
  Future<void> _xemQuen() async {
    final iso = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final q in _quen)
              ListTile(
                leading: const Icon(Icons.warning_amber, color: AppStyle.danger),
                title: Text('${q['ten']} · ${_tenCa(q['maca'] as String?)}'),
                subtitle: Text('${thuNgay('${q['ngaylam']}')} · '
                    'vào ${_gioHienThi('${q['giovao']}')}, chưa có giờ ra'),
                onTap: () => Navigator.pop(ctx, '${q['ngaylam']}'),
              ),
          ],
        ),
      ),
    );
    if (iso == null || !mounted) return;
    setState(() => _ngay = DateTime.parse(iso));
    _load();
  }

  TimeOfDay _gio(dynamic v) {
    final p = '$v'.split(':');
    return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  String _chuoiGio(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// Hộp thoại sửa công: giờ vào, giờ ra và lý do. Chưa có giờ nào thì điền
  /// sẵn giờ của ca. Server kiểm tra quyền, tuần đã trả lương và ghi nhật ký.
  Future<void> _suaCong(Map<String, dynamic> c) async {
    if (c['da_tra'] == true) {
      showMsg(context, 'Tuần này đã trả lương, không sửa công được nữa.');
      return;
    }
    var vao = _gio(c['giovao'] ?? c['giobatdau']);
    var ra = _gio(c['giora'] ?? c['gioketthuc']);
    final lydoCtl = TextEditingController();
    String? loi;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          Widget dongGio(String nhan, TimeOfDay gio, ValueChanged<TimeOfDay> doi) =>
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(nhan),
                trailing: Text(_chuoiGio(gio),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
                onTap: () async {
                  final t =
                  await showTimePicker(context: ctx, initialTime: gio);
                  if (t != null && ctx.mounted) setD(() => doi(t));
                },
              );

          return AlertDialog(
            title: Text('Sửa công: ${c['ten']}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_tenCa(c['maca'] as String?)} · ${ngayVN(_ngayIso)} · '
                        '${_gioHienThi('${c['giobatdau']}')} - ${_gioHienThi('${c['gioketthuc']}')}',
                    style: const TextStyle(color: AppStyle.soft, fontSize: 13),
                  ),
                  dongGio('Giờ vào', vao, (t) => vao = t),
                  dongGio('Giờ ra', ra, (t) => ra = t),
                  TextField(
                    controller: lydoCtl,
                    maxLength: 300,
                    minLines: 1,
                    maxLines: 3,
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      labelText: 'Lý do sửa',
                      hintText: 'VD: quên bấm chấm công ra',
                      errorText: loi,
                    ),
                  ),
                  const Text(
                    'Nhân viên sẽ nhận thông báo. Mỗi lần sửa đều được ghi lại.',
                    style: TextStyle(color: AppStyle.soft, fontSize: 12),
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
                onPressed: () {
                  if (ra.hour * 60 + ra.minute <= vao.hour * 60 + vao.minute) {
                    setD(() => loi = 'Giờ ra phải sau giờ vào');
                  } else if (lydoCtl.text.trim().length < 5) {
                    setD(() => loi = 'Ghi lý do, ít nhất 5 ký tự');
                  } else {
                    Navigator.pop(ctx, true);
                  }
                },
                child: const Text('Lưu'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) return;

    try {
      await callRpc('ql_sua_cham_cong', {
        'p_madangky': c['madangky'],
        'p_giovao': _chuoiGio(vao),
        'p_giora': _chuoiGio(ra),
        'p_lydo': lydoCtl.text.trim(),
      });
      if (!mounted) return;
      showMsg(context, 'Đã sửa công của ${c['ten']}');
      await _load();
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
        title: const Text('Chấm công'),
        actions: [
          IconButton(
            tooltip: 'Chọn ngày',
            icon: const Icon(Icons.calendar_month),
            onPressed: _chonNgay,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              ngayVN(_ngayIso),
              textAlign: TextAlign.center,
              style:
              const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
          if (_quen.isNotEmpty)
            ListTile(
              tileColor: const Color(0xFFFFF3E0),
              leading: const Icon(Icons.warning_amber, color: AppStyle.danger),
              title: Text('${_quen.length} ca quên chấm công ra'),
              subtitle: const Text('Đang bị tính 0 đồng. Chạm để xem và sửa.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _xemQuen,
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? ListView(children: [
                const SizedBox(height: 60),
                Center(
                    child: Text(_error!,
                        style:
                        const TextStyle(color: AppStyle.danger))),
              ])
                  : _ds.isEmpty
                  ? ListView(children: const [
                SizedBox(height: 80),
                Center(
                  child: Text(
                    'Không có ca nào đã chốt lịch trong ngày này.',
                    style: TextStyle(color: AppStyle.soft),
                  ),
                ),
              ])
                  : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _ds.length,
                itemBuilder: (_, i) => _dong(_ds[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dong(Map<String, dynamic> c) {
    final sua = c['sua'] as Map?;
    final homNay = isoOf(DateTime.now());
    final suaDuoc = _ngayIso.compareTo(homNay) <= 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape:
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        onTap: suaDuoc ? () => _suaCong(c) : null,
        title: Text('${c['ten']} · ${_tenCa(c['maca'] as String?)}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          (c['giovao'] != null
              ? 'Vào ${_gioHienThi('${c['giovao']}')}'
              '${c['giora'] != null ? ' · Ra ${_gioHienThi('${c['giora']}')}' : ''}'
              '${c['sogiolam'] != null ? ' · ${c['sogiolam']} giờ' : ''}'
              : 'Giờ ca: ${_gioHienThi('${c['giobatdau']}')} - ${_gioHienThi('${c['gioketthuc']}')}') +
              (sua != null
                  ? '\nĐã sửa bởi ${sua['nguoi'] ?? '(không rõ)'}: ${sua['lydo']}'
                  : ''),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _mauTrangThai(c['trangthai'] as String?).withAlpha(31),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            // Ca quên chốt lịch: sửa công xong thì ca được chốt
            c['chua_chot'] == true && c['giovao'] == null
                ? 'Chưa chốt'
                : _tenTrangThai(c['trangthai'] as String?),
            style: TextStyle(
                color: _mauTrangThai(c['trangthai'] as String?),
                fontWeight: FontWeight.w600,
                fontSize: 12),
          ),
        ),
      ),
    );
  }
}