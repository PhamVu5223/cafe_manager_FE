// lib/thongke_page.dart
// THỐNG KÊ NHÂN SỰ: dành cho quản lý và admin (cả 2 vai trò xem như nhau).
//   - Tab "Theo tháng": với MỘT tháng được chọn, liệt kê theo từng nhân
//     viên: tổng giờ làm, số lượt đi trễ/về sớm/vắng, lương cơ bản/phụ
//     cấp/thưởng/phạt/tổng nhận; kèm bảng xếp hạng đi trễ nhiều nhất và
//     giờ công cao nhất. Dùng lại đúng công thức tính lương của trang
//     "Bảng lương" (RPC ql_thongke_thang gọi _tinh_luong_tuan) nên số
//     liệu luôn khớp nhau.
//   - Tab "Quỹ lương": tổng quỹ lương (lương + phụ cấp + thưởng - phạt)
//     của TOÀN QUÁN theo từng tuần gần đây, vẽ dạng biểu đồ cột đơn giản
//     tự vẽ bằng widget (không cần thêm thư viện biểu đồ) để thấy xu
//     hướng chi phí nhân sự tăng/giảm theo thời gian.
//
// KHÔNG có thống kê doanh thu: hệ thống hiện chỉ quản lý nhân sự, không
// lưu dữ liệu bán hàng/hóa đơn nên không có số liệu để thống kê.
import 'package:flutter/material.dart';

import 'app_style.dart';
import 'AppSession.dart';
import 'leave_shift_widgets.dart';

class ThongKePage extends StatefulWidget {
  const ThongKePage({super.key});

  @override
  State<ThongKePage> createState() => _ThongKePageState();
}

class _ThongKePageState extends State<ThongKePage>
    with SingleTickerProviderStateMixin {
  late final _tab = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Thống kê nhân sự'),
        bottom: TabBar(
          controller: _tab,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(text: 'Theo tháng'),
            Tab(text: 'Quỹ lương theo tuần'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: const [_ThangTab(), _QuyLuongTab()],
      ),
    );
  }
}

// =======================================================================
// TAB 1: THEO THÁNG
// =======================================================================
class _ThangTab extends StatefulWidget {
  const _ThangTab();
  @override
  State<_ThangTab> createState() => _ThangTabState();
}

class _ThangTabState extends State<_ThangTab> {
  int _thang = 0; // 0 = tháng này, -1 = tháng trước, ... tối đa -11
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _ds = [];
  int _nam = DateTime.now().year;
  int _thangSo = DateTime.now().month;
  bool _tamTinh = false;
  int _reqId = 0;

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
      final res = await callRpc('ql_thongke_thang', {'p_thang': _thang});
      if (!mounted || id != _reqId) return;
      final m = Map<String, dynamic>.from(res as Map);
      setState(() {
        _ds = asList(m['ds']);
        _nam = m['nam'] as int;
        _thangSo = m['thang'] as int;
        _tamTinh = m['tam_tinh'] == true;
      });
    } catch (e) {
      if (mounted && id == _reqId) setState(() => _error = errText(e));
    } finally {
      if (mounted && id == _reqId) setState(() => _loading = false);
    }
  }

  void _move(int delta) {
    final next = _thang + delta;
    if (next < -11 || next > 0) return;
    setState(() => _thang = next);
    _load();
  }

  String _h(num v) {
    final d = v.toDouble();
    return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Tháng trước',
                icon: const Icon(Icons.chevron_left),
                onPressed: (_loading || _thang <= -11) ? null : () => _move(-1),
              ),
              Expanded(
                child: Text('Tháng $_thangSo/$_nam${_thang == 0 ? ' (hiện tại)' : ''}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: AppStyle.ink)),
              ),
              IconButton(
                tooltip: 'Tháng sau',
                icon: const Icon(Icons.chevron_right),
                onPressed: (_loading || _thang >= 0) ? null : () => _move(1),
              ),
            ],
          ),
        ),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(_error!, _load);
    if (_ds.isEmpty) return const EmptyNote('Chưa có dữ liệu trong tháng này');

    num tongGio = 0, tongNhan = 0;
    int tongDiTre = 0, tongVeSom = 0, tongVang = 0;
    for (final n in _ds) {
      tongGio += n['tong_gio'] as num;
      tongNhan += n['tong_nhan'] as num;
      tongDiTre += n['so_di_tre'] as int;
      tongVeSom += n['so_ve_som'] as int;
      tongVang += n['so_vang'] as int;
    }

    final topDiTre = [..._ds]
      ..sort((a, b) => (b['so_di_tre'] as int).compareTo(a['so_di_tre'] as int));
    final topDiTreTop5 =
    topDiTre.where((n) => (n['so_di_tre'] as int) > 0).take(5).toList();

    final topGio = [..._ds]
      ..sort((a, b) => (b['tong_gio'] as num).compareTo(a['tong_gio'] as num));
    final topGioTop5 = topGio.take(5).toList();

    final vangNhieu =
    _ds.where((n) => (n['so_vang'] as int) >= 2).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (_tamTinh)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: InfoBanner(
                  'Tháng đang chạy dở: số liệu mới chỉ tính đến hôm nay, có thể còn thay đổi.'),
            ),
          // ---- Tổng quan toàn quán ----
          CardBox(
            child: Row(
              children: [
                Expanded(
                    child: _stat('Tổng giờ công', _h(tongGio), AppStyle.primary)),
                Expanded(
                    child: _stat('Tổng chi lương', '${vnd(tongNhan)} đ', kGreen)),
                Expanded(child: _stat('Lượt đi trễ', '$tongDiTre', kAmber)),
                Expanded(
                    child:
                    _stat('Lượt vắng', '$tongVang', AppStyle.danger)),
              ],
            ),
          ),
          if (vangNhieu.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 2),
              child: InfoBanner(
                  'Nghỉ/vắng từ 2 buổi trở lên trong tháng: '
                      '${vangNhieu.map((n) => n['tennhansu']).join(', ')}.'),
            ),

          if (topDiTreTop5.isNotEmpty) ...[
            const SectionTitle('Đi trễ nhiều nhất'),
            CardBox(
              child: Column(
                children: [
                  for (final n in topDiTreTop5)
                    _rankRow(n['tennhansu'] as String,
                        '${n['so_di_tre']} lượt', kAmber),
                ],
              ),
            ),
          ],
          const SectionTitle('Giờ công cao nhất'),
          CardBox(
            child: Column(
              children: [
                for (final n in topGioTop5)
                  _rankRow(n['tennhansu'] as String,
                      '${_h(n['tong_gio'] as num)} giờ', AppStyle.primary),
              ],
            ),
          ),

          const SectionTitle('Chi tiết từng nhân viên'),
          for (final n in _ds) _employeeCard(n),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, Color color) {
    return Column(
      children: [
        Text(value,
            style: TextStyle(
                fontWeight: FontWeight.bold, fontSize: 15, color: color)),
        const SizedBox(height: 2),
        Text(label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: AppStyle.soft)),
      ],
    );
  }

  Widget _rankRow(String ten, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
              child: Text(ten, style: const TextStyle(color: AppStyle.ink))),
          Text(value,
              style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }

  Widget _employeeCard(Map<String, dynamic> n) {
    final off = n['trangthai_nhansu'] == 'vo_hieu';
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${n['tennhansu']}${off ? ' · Vô hiệu' : ''}',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: off ? AppStyle.soft : AppStyle.ink)),
              ),
              Text('${vnd(n['tong_nhan'] as num)} đ',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppStyle.primary)),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _tag('${_h(n['tong_gio'] as num)} giờ', AppStyle.primary),
              if ((n['so_di_tre'] as int) > 0)
                _tag('${n['so_di_tre']} đi trễ', kAmber),
              if ((n['so_ve_som'] as int) > 0)
                _tag('${n['so_ve_som']} về sớm', kAmber),
              if ((n['so_vang'] as int) > 0)
                _tag('${n['so_vang']} vắng', AppStyle.danger),
              _tag('${n['so_ca_tong']} ca', AppStyle.soft),
            ],
          ),
          const SizedBox(height: 6),
          Text(
              'Lương: ${vnd(n['tien_luong_co_ban'] as num)} đ'
                  '${(n['tong_phucap'] as num) > 0 ? ' · Phụ cấp: ${vnd(n['tong_phucap'] as num)} đ' : ''}'
                  '${(n['tong_thuong'] as num) > 0 ? ' · Thưởng: ${vnd(n['tong_thuong'] as num)} đ' : ''}'
                  '${(n['tong_phat'] as num) > 0 ? ' · Phạt: -${vnd(n['tong_phat'] as num)} đ' : ''}',
              style: const TextStyle(fontSize: 12, color: AppStyle.soft)),
        ],
      ),
    );
  }

  Widget _tag(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
        color: color.withAlpha(28), borderRadius: BorderRadius.circular(20)),
    child: Text(text,
        style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.w600, color: color)),
  );
}

// =======================================================================
// TAB 2: QUỸ LƯƠNG THEO TUẦN
// =======================================================================
class _QuyLuongTab extends StatefulWidget {
  const _QuyLuongTab();
  @override
  State<_QuyLuongTab> createState() => _QuyLuongTabState();
}

class _QuyLuongTabState extends State<_QuyLuongTab> {
  int _soTuan = 12;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _ds = [];
  int _reqId = 0;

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
      await callRpc('ql_thongke_quyluong', {'p_so_tuan': _soTuan});
      if (!mounted || id != _reqId) return;
      final m = Map<String, dynamic>.from(res as Map);
      setState(() => _ds = asList(m['ds']));
    } catch (e) {
      if (mounted && id == _reqId) setState(() => _error = errText(e));
    } finally {
      if (mounted && id == _reqId) setState(() => _loading = false);
    }
  }

  void _chonSoTuan(int v) {
    if (v == _soTuan) return;
    setState(() => _soTuan = v);
    _load();
  }

  void _chiTiet(Map<String, dynamic> w) {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tuần ${thuNgay(w['tuan_tu_ngay'] as String).split(', ').last}'
                  ' – ${dm(isoOf(DateTime.parse('${w['tuan_tu_ngay']}').add(const Duration(days: 6))))}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppStyle.ink)),
              const SizedBox(height: 12),
              _line('Tổng giờ công', '${w['tong_gio']} giờ'),
              _line('Lương cơ bản', '${vnd(w['tien_luong_co_ban'] as num)} đ'),
              _line('Phụ cấp', '${vnd(w['tong_phucap'] as num)} đ'),
              _line('Thưởng', '${vnd(w['tong_thuong'] as num)} đ'),
              _line('Phạt', '-${vnd(w['tong_phat'] as num)} đ'),
              const Divider(),
              _line('Tổng quỹ lương', '${vnd(w['tong_quy'] as num)} đ',
                  bold: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(String label, String value, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(color: AppStyle.soft))),
        Text(value,
            style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                color: bold ? AppStyle.primary : AppStyle.ink)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 8, label: Text('8 tuần')),
              ButtonSegment(value: 12, label: Text('12 tuần')),
              ButtonSegment(value: 26, label: Text('26 tuần')),
            ],
            selected: {_soTuan},
            onSelectionChanged: (s) => _chonSoTuan(s.first),
          ),
        ),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(_error!, _load);
    if (_ds.isEmpty) return const EmptyNote('Chưa có dữ liệu');

    final maxVal = _ds
        .map((w) => (w['tong_quy'] as num).toDouble())
        .fold<double>(1, (a, b) => b > a ? b : a);
    final tong = _ds.fold<num>(0, (a, w) => a + (w['tong_quy'] as num));
    final tb = tong / _ds.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        CardBox(
          child: Row(
            children: [
              Expanded(
                  child: Column(children: [
                    Text('${vnd(tong)} đ',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: kGreen)),
                    const SizedBox(height: 2),
                    const Text('Tổng cả giai đoạn',
                        style: TextStyle(fontSize: 11, color: AppStyle.soft)),
                  ])),
              Expanded(
                  child: Column(children: [
                    Text('${vnd(tb.round())} đ',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: AppStyle.primary)),
                    const SizedBox(height: 2),
                    const Text('Trung bình / tuần',
                        style: TextStyle(fontSize: 11, color: AppStyle.soft)),
                  ])),
            ],
          ),
        ),
        const SectionTitle('Quỹ lương theo từng tuần (chạm cột để xem chi tiết)'),
        CardBox(
          child: SizedBox(
            height: 190,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final w in _ds)
                    GestureDetector(
                      onTap: () => _chiTiet(w),
                      child: Container(
                        width: 46,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(_ngan(w['tong_quy'] as num),
                                style: const TextStyle(
                                    fontSize: 9, color: AppStyle.soft)),
                            const SizedBox(height: 3),
                            Container(
                              height: 130 *
                                  ((w['tong_quy'] as num).toDouble() / maxVal)
                                      .clamp(0.02, 1.0),
                              decoration: BoxDecoration(
                                color: AppStyle.primary,
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4)),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(dm(isoOf(DateTime.parse('${w['tuan_tu_ngay']}'))),
                                style: const TextStyle(
                                    fontSize: 10, color: AppStyle.ink)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Rút gọn số tiền cho vừa nhãn trên cột (1250000 -> "1,25tr").
  String _ngan(num v) {
    if (v >= 1000000) {
      final tr = v / 1000000;
      return '${tr.toStringAsFixed(tr == tr.roundToDouble() ? 0 : 2)}tr';
    }
    if (v >= 1000) return '${(v / 1000).round()}k';
    return v.round().toString();
  }
}