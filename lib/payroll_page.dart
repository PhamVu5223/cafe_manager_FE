// lib/payroll_page.dart
// BẢNG LƯƠNG: quản lý / admin xem và chỉnh lương của từng nhân viên theo tuần.
// Hai loại khoản khác nhau, tránh nhầm lẫn:
//   - "Mức cố định": lương theo giờ + phụ cấp mặc định -> áp dụng cho MỌI tuần
//     từ lúc lưu trở đi (lưu trên hồ sơ nhân sự, bảng nhansu).
//   - "Khoản riêng của tuần đang xem": phụ cấp (có thể ghi đè mức mặc định),
//     thưởng, phạt, ghi chú, đã trả hay chưa -> chỉ áp dụng cho đúng tuần đó
//     (bảng luongtuan).
// Thưởng ngày lễ KHÔNG nhập tay ở đây: khai báo ở trang "Ngày lễ", hệ thống tự
// nhân hệ số vào tiền ca những ngày đó.
import 'package:flutter/material.dart';

import 'app_style.dart';
import 'AppSession.dart';
import 'holiday_page.dart';
import 'leave_shift_widgets.dart';

class PayrollPage extends StatefulWidget {
  const PayrollPage({super.key});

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

  Future<void> _openHolidays() async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const HolidayPage()));
    _load(); // hệ số lễ vừa đổi có thể làm tiền tuần này đổi theo
  }

  // ---------- hộp thoại sửa lương 1 nhân viên ----------
  Future<void> _edit(Map<String, dynamic> n) async {
    String s(num v) => v.round().toString();
    final luongCtl = TextEditingController(text: s(n['luongtheogio'] as num));
    final phucapMacDinhCtl =
    TextEditingController(text: s(n['phucap_macdinh'] as num));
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
                  const Text('Mức cố định (áp dụng mọi tuần từ nay)',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppStyle.primary)),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: luongCtl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Lương theo giờ', suffixText: 'đ/giờ'),
                    validator: soKhongAm,
                  ),
                  TextFormField(
                    controller: phucapMacDinhCtl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Phụ cấp mặc định mỗi tuần',
                        helperText: 'Chỉ tính khi tuần đó có đi làm',
                        suffixText: 'đ'),
                    validator: soKhongAm,
                  ),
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
                    value: daTra,
                    onChanged: (v) => setD(() => daTra = v),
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
      // Mức cố định trên hồ sơ (chỉ gọi khi có gì đó để lưu luôn, kể cả không đổi).
      await callRpc('ql_dat_luong', {
        'p_manhansu': n['manhansu'],
        'p_luongtheogio': num.parse(luongCtl.text),
        'p_phucap': num.parse(phucapMacDinhCtl.text),
      });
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
      showMsg(context, 'Đã lưu lương của ${n['tennhansu']}');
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
            tooltip: 'Ngày lễ',
            icon: const Icon(Icons.celebration_outlined),
            onPressed: _openHolidays,
          ),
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
              onTap: () => _edit(n),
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