import 'package:flutter/material.dart';

import '../for_all/fa_app_style.dart';
import '../for_all/fa_app_session.dart';
import '../for_all/fa_widget_nghiphep_passca.dart';

class PayrollPage extends StatefulWidget {
  /// true khi admin mở trang: được mở lại tuần đã trả lương.
  final bool laAdmin;

  const PayrollPage({super.key, this.laAdmin = false});

  @override
  State<PayrollPage> createState() => _PayrollPageState();
}

class _PayrollPageState extends State<PayrollPage> {
  late DateTime _monday = _thisMonday();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _ds = [];
  DateTime? _tuNgay;
  DateTime? _denNgay;
  int _reqId = 0;

  static DateTime _thisMonday() {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    return today.subtract(Duration(days: today.weekday - 1));
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = ++_reqId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res =
      await callRpc('ql_bang_luong_tuan', {'p_tuan_tu_ngay': isoOf(_monday)});
      if (!mounted || id != _reqId) return;
      final m = Map<String, dynamic>.from(res as Map);
      setState(() {
        _ds = asList(m['ds']);
        _tuNgay = DateTime.parse('${m['tu_ngay']}');
        _denNgay = DateTime.parse('${m['den_ngay']}');
      });
    } catch (e) {
      if (mounted && id == _reqId) setState(() => _error = errText(e));
    } finally {
      if (mounted && id == _reqId) setState(() => _loading = false);
    }
  }

  void _move(int weeks) {
    setState(() => _monday = _monday.add(Duration(days: 7 * weeks)));
    _load();
  }

  // Tuần đang xem đã kết thúc chưa. Server chỉ cho đánh dấu "Đã trả" khi hết tuần.
  bool get _tuanDaKetThuc =>
      _monday.isBefore(_thisMonday());

  // ---------- tuần đã trả lương: chỉ xem, admin có thể mở lại ----------
  Future<void> _xemTuanDaTra(Map<String, dynamic> n) async {
    final moLai = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${n['tennhansu']}'),
        content: Text(
          'Tuần này đã trả ${vnd(n['tong'] as num)} đ và đã khóa, không sửa được.\n\n'
          '${widget.laAdmin ? 'Nếu cần sửa, hãy mở lại và ghi lý do.' : 'Nếu cần sửa, hãy nhờ admin mở lại.'}',
        ),
        actions: [
          if (widget.laAdmin)
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Mở lại',
                    style: TextStyle(color: AppStyle.danger))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
    if (moLai == true && mounted) await _moLai(n);
  }

  /// Admin mở lại tuần đã trả. Lý do được lưu vào nhật ký trên server.
  Future<void> _moLai(Map<String, dynamic> n) async {
    final lydoCtl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Mở lại lương của ${n['tennhansu']}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: lydoCtl,
            autofocus: true,
            maxLength: 300,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(labelText: 'Lý do mở lại'),
            validator: (v) => (v ?? '').trim().length < 5
                ? 'Lý do tối thiểu 5 ký tự'
                : null,
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.danger),
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Mở lại'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await callRpc('ad_mo_lai_luong', {
        'p_manhansu': n['manhansu'],
        'p_tuan_tu_ngay': isoOf(_monday),
        'p_lydo': lydoCtl.text.trim(),
      });
      if (!mounted) return;
      showMsg(context, 'Đã mở lại, nhớ đánh dấu đã trả sau khi sửa');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  // ---------- hộp thoại sửa khoản riêng trong tuần của 1 nhân viên ----------
  // Lương theo giờ và phụ cấp mặc định sửa ở qa_danh_sach_nhan_su.dart.
  Future<void> _edit(Map<String, dynamic> n) async {
    String s(num v) => v.round().toString();
    final phucapTuanCtl = TextEditingController(text: s(n['phucap'] as num));
    final thuongCtl = TextEditingController(text: s(n['thuong'] as num));
    final phatCtl = TextEditingController(text: s(n['phat'] as num));
    final ghichuCtl = TextEditingController(text: '${n['ghichu'] ?? ''}');
    bool daTra = n['trangthai'] == 'da_tra';
    final formKey = GlobalKey<FormState>();
    String? Function(String?) soKhongAm = (v) {
      final x = num.tryParse((v ?? '').trim());
      return (x == null || x < 0) ? 'Số không hợp lệ' : null;
    };

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('${n['tennhansu']}'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      'Lương ${vnd(n['luongtheogio'] as num)} đ/giờ · '
                      'phụ cấp mặc định ${vnd(n['phucap_macdinh'] as num)} đ/tuần',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, color: AppStyle.ink)),
                  const SizedBox(height: 2),
                  const Text('Muốn đổi hai mức này, vào danh sách nhân viên.',
                      style: TextStyle(fontSize: 12, color: AppStyle.soft)),
                  const Divider(height: 28),
                  Text(
                      'Khoản riêng tuần ${dm(isoOf(_tuNgay!))} – ${dm(isoOf(_denNgay!))}',
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppStyle.primary)),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: phucapTuanCtl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Phụ cấp tuần này',
                        helperText: 'Để khác mức mặc định nếu muốn',
                        suffixText: 'đ'),
                    validator: soKhongAm,
                  ),
                  TextFormField(
                    controller: thuongCtl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Thưởng', suffixText: 'đ'),
                    validator: soKhongAm,
                  ),
                  TextFormField(
                    controller: phatCtl,
                    keyboardType: TextInputType.number,
                    decoration:
                    const InputDecoration(labelText: 'Phạt', suffixText: 'đ'),
                    validator: soKhongAm,
                  ),
                  TextFormField(
                    controller: ghichuCtl,
                    maxLength: 200,
                    decoration: const InputDecoration(labelText: 'Ghi chú'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Đã trả lương tuần này'),
                    subtitle: Text(_tuanDaKetThuc
                        ? 'Lưu xong sẽ khóa tuần này'
                        : 'Chỉ đánh dấu được khi đã hết tuần'),
                    value: daTra,
                    onChanged: _tuanDaKetThuc
                        ? (v) => setD(() => daTra = v)
                        : null,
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
      ),
    );
    if (ok != true || !mounted) return;

    try {
      // Khoản riêng của tuần đang xem.
      await callRpc('ql_dat_luongtuan', {
        'p_manhansu': n['manhansu'],
        'p_tuan_tu_ngay': isoOf(_monday),
        'p_phucap': num.parse(phucapTuanCtl.text),
        'p_thuong': num.parse(thuongCtl.text),
        'p_phat': num.parse(phatCtl.text),
        'p_ghichu': ghichuCtl.text.trim(),
        'p_da_tra': daTra,
      });
      if (!mounted) return;
      showMsg(context, 'Đã lưu phiếu lương tuần của ${n['tennhansu']}');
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
        title: const Text('Bảng lương'),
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
          _navigator(),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _navigator() {
    final isThisWeek = isoOf(_monday) == isoOf(_thisMonday());
    final label = _tuNgay == null
        ? 'Tuần'
        : 'Tuần ${dm(isoOf(_tuNgay!))} – ${dm(isoOf(_denNgay!))}${isThisWeek ? ' (tuần này)' : ''}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Tuần trước',
            icon: const Icon(Icons.chevron_left),
            onPressed: _loading ? null : () => _move(-1),
          ),
          Expanded(
            child: Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppStyle.ink)),
          ),
          IconButton(
            tooltip: 'Tuần sau',
            icon: const Icon(Icons.chevron_right),
            onPressed: _loading ? null : () => _move(1),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(_error!, _load);
    if (_ds.isEmpty) return const EmptyNote('Chưa có nhân viên nào');

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _ds.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final n = _ds[i];
          final off = n['trangthai_nhansu'] == 'vo_hieu';
          final tong = n['tong'] as num;
          final gio = n['gio'] as num;
          final tongDk = (n['tong_dukien'] as num?) ?? tong;
          final gioDk = (n['gio_dukien'] as num?) ?? gio;
          Widget status;
          if (n['trangthai'] == 'da_tra') {
            status = const StatusChip('Đã trả', kGreen);
          } else if (n['trangthai'] == 'chua_tra') {
            status = const StatusChip('Chưa trả', kAmber);
          } else {
            status = const StatusChip('Chưa chốt', AppStyle.soft);
          }
          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppStyle.radius),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppStyle.radius),
              onTap: () => n['trangthai'] == 'da_tra'
                  ? _xemTuanDaTra(n)
                  : _edit(n),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                              '${n['tennhansu']}${off ? ' · Vô hiệu' : ''}',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: off ? AppStyle.soft : AppStyle.ink)),
                        ),
                        status,
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                        '${gio.toStringAsFixed(gio == gio.roundToDouble() ? 0 : 1)} giờ · '
                            '${vnd(n['luongtheogio'] as num)} đ/giờ'
                            '${(n['thuong'] as num) > 0 ? ' · +${vnd(n['thuong'] as num)} thưởng' : ''}'
                            '${(n['phat'] as num) > 0 ? ' · -${vnd(n['phat'] as num)} phạt' : ''}',
                        style: const TextStyle(fontSize: 12, color: AppStyle.soft)),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('${vnd(tong)} đ',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: AppStyle.primary)),
                        const Text(' · thực tế',
                            style:
                            TextStyle(fontSize: 11, color: AppStyle.soft)),
                      ],
                    ),
                    Text(
                        'Dự kiến theo lịch đã chốt: ${vnd(tongDk)} đ '
                            '(${gioDk.toStringAsFixed(gioDk == gioDk.roundToDouble() ? 0 : 1)} giờ)',
                        style: const TextStyle(fontSize: 11, color: kAmber)),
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